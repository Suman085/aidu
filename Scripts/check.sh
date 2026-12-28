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
open="$("$aidu" --json)"
closed="$(sandbox-exec -p '(version 1) (allow default) (deny network*) (deny file-write*)' "$aidu" --json)" \
    || fail "it needs to write or to connect"
python3 - "$open" "$closed" << 'END' || fail "the answer is different when writing and connecting are forbidden"
import json, sys
open_report, closed_report = map(json.loads, sys.argv[1:])
print(f"{open_report['bytes']:,} bytes, and {closed_report['bytes']:,} when forbidden")
# Other programs may write in between.
assert abs(open_report["bytes"] - closed_report["bytes"]) <= 0.02 * max(1, open_report["bytes"])
assert [app["id"] for app in open_report["apps"]] == [app["id"] for app in closed_report["apps"]]
END

echo "== Nothing in the code that deletes, writes or connects"
if grep -rnE 'removeItem|trashItem|unlink|rmdir|rename\(|moveItem|copyItem|createFile|createDirectory|createSymbolicLink|\.write\(|FileHandle\(for(Writing|Updating)|O_(WRONLY|RDWR|CREAT)|truncate|URLSession|NWConnection|CFNetwork|socket\(|import Network' Sources; then
    fail "see above"
fi

echo "All is well."
