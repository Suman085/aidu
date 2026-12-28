#!/bin/bash
# Runs the program itself, and checks what the README promises.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
aidu="$(swift build -c release --show-bin-path)/aidu"
fail() { echo "FAILED: $1" >&2; exit 1; }

echo "== In a terminal"
seen="$(python3 Scripts/in-terminal.py 80 "$aidu")" || fail "it ended with an error in a terminal"
echo "$seen"
grep -q "aidu --all" <<< "$seen" || grep -q "No AI app" <<< "$seen" || fail "no hints in a terminal"

echo "== In a pipe"
plain="$("$aidu")"
if grep -q $'\033' <<< "$plain"; then fail "colors in a pipe"; fi
if grep -q "mopup.online" <<< "$plain"; then fail "a link to Mopup in a pipe"; fi

echo "== Something it doesn't know"
status=0
"$aidu" --delete 2> /dev/null || status=$?
[ "$status" -eq 2 ] || fail "an unknown option should end with 2, not $status"

echo "== With writing and the network forbidden by macOS"
# Here, and in a made-up home folder, because the Macs this runs on for every change have no AI apps.
temporary="$(mktemp -d)"
trap 'rm -r "$temporary"' EXIT
made_up="$temporary/home"
mkdir -p "$made_up/.claude/projects" "$made_up/.cache/whisper"
head -c 20000000 /dev/urandom > "$made_up/.claude/projects/chat.jsonl"
head -c 60000000 /dev/urandom > "$made_up/.cache/whisper/base.pt"
for home in "$HOME" "$made_up"; do
    export CFFIXED_USER_HOME="$home"
    # At the same time, because other programs may be writing.
    "$aidu" --json > "$temporary/open.json" &
    sandbox-exec -p '(version 1) (allow default) (deny network*) (deny file-write*)' "$aidu" --json > "$temporary/closed.json" \
        || fail "it needs to write or to connect"
    wait $!
    python3 - "$temporary/open.json" "$temporary/closed.json" << 'END' || fail "the answer is different when writing and connecting are forbidden"
import json, sys
open_report, closed_report = (json.load(open(path)) for path in sys.argv[1:])
print(f"{open_report['bytes']:,} bytes, and {closed_report['bytes']:,} when forbidden")
assert abs(open_report["bytes"] - closed_report["bytes"]) <= 0.01 * open_report["bytes"]
assert [app["id"] for app in open_report["apps"]] == [app["id"] for app in closed_report["apps"]]
END
done
"$aidu" whisper
counted="$("$aidu" --json whisper | python3 -c 'import json, sys; print(json.load(sys.stdin)["bytes"])')"
taken=$(($(du -k "$made_up/.cache/whisper/base.pt" | cut -f1) * 1024))
[ "$counted" -eq "$taken" ] || fail "a model takes $taken bytes on this disk, and aidu says $counted"
unset CFFIXED_USER_HOME

echo "== Nothing in the code that deletes, writes or connects"
if grep -rnE 'removeItem|trashItem|unlink|rmdir|rename\(|moveItem|copyItem|createFile|createDirectory|createSymbolicLink|\.write\(|FileHandle\(for(Writing|Updating)|O_(WRONLY|RDWR|CREAT)|truncate|URLSession|NWConnection|CFNetwork|socket\(|import Network' Sources; then
    fail "see above"
fi

echo "All is well."
