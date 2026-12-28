#!/bin/bash
# Builds aidu for Apple silicon and Intel, signs it, has Apple notarize it, and leaves it in dist/
# as a zip with its checksum. Publishes nothing.
#
# It needs a Developer ID certificate in the keychain, and the notarytool profile named in
# NOTARY_PROFILE (made once with: xcrun notarytool store-credentials).
set -euo pipefail
cd "$(dirname "$0")/.."

[ -z "$(git status --porcelain)" ] || { echo "Commit first, so the release is what the repository has." >&2; exit 1; }
version="$(sed -n 's/^public let version = "\(.*\)"$/\1/p' Sources/AiduCore/Command.swift)"
[ -n "$version" ] || { echo "No version in Command.swift" >&2; exit 1; }
identity="$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: .*\)"/\1/p' | head -1)"
[ -n "$identity" ] || { echo "No Developer ID certificate in the keychain" >&2; exit 1; }

mkdir -p dist
builds=()
for arch in arm64 x86_64; do
    swift build -c release --arch "$arch" --scratch-path ".build/$arch" &
    builds+=($!)
done
for build in "${builds[@]}"; do wait "$build"; done
lipo -create -output dist/aidu \
    "$(swift build -c release --arch arm64 --scratch-path .build/arm64 --show-bin-path)/aidu" \
    "$(swift build -c release --arch x86_64 --scratch-path .build/x86_64 --show-bin-path)/aidu"
strip -x dist/aidu
codesign --force --options runtime --timestamp --identifier online.mopup.aidu --sign "$identity" dist/aidu
codesign --verify --strict dist/aidu

zip="aidu-$version-macos.zip"
ditto -c -k dist/aidu "dist/$zip"
xcrun notarytool submit "dist/$zip" --keychain-profile "${NOTARY_PROFILE:-mopup-notary}" --wait | tee dist/notary.txt
grep -q "status: Accepted" dist/notary.txt || { echo "Apple didn't accept it" >&2; exit 1; }
(cd dist && shasum -a 256 "$zip" | tee "$zip.sha256")
lipo -archs dist/aidu
