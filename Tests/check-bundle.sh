#!/bin/bash
# Check the actual Release product, including any untracked files copied by Xcode.
# Accept either a built app or a local .xcarchive. Does not sign or upload.
set -euo pipefail
app="${1:?Pass the path to Awaaz.app or its .xcarchive}"
if [[ "$app" == *.xcarchive ]]; then app="$app/Products/Applications/Awaaz.app"; fi
root="$(cd "$(dirname "$0")/.." && pwd)"
resources="$app"
binary="$app/Awaaz"
info="$app/Info.plist"
if [[ -d "$app/Contents" ]]; then
  resources="$app/Contents/Resources"
  binary="$app/Contents/MacOS/Awaaz"
  info="$app/Contents/Info.plist"
fi
test -f "$binary"
plutil -lint "$info" "$resources/PrivacyInfo.xcprivacy"
for key in CFBundleIdentifier NSCameraUsageDescription NSMicrophoneUsageDescription NSSpeechRecognitionUsageDescription; do
  test -n "$(plutil -extract "$key" raw "$info")"
done
cmp "$root/Awaaz/PrivacyInfo.xcprivacy" "$resources/PrivacyInfo.xcprivacy"
for file in Credits.txt Everyday.txt; do
  cmp "$root/Awaaz/Media/$file" "$resources/$file"
done
# Xcode optimizes iOS PNGs into CgBI. Verify the decoded size and alpha.
properties() { sips -g pixelWidth -g pixelHeight -g hasAlpha "$1" | tail -n 3; }
for file in Pair.png Mira.png; do
  test -s "$resources/$file"
  test "$(properties "$root/Awaaz/Media/$file")" = "$(properties "$resources/$file")"
done
for dir in Signs Letters; do
  diff -rq -x .DS_Store "$root/Awaaz/Media/$dir" "$resources/$dir"
done
if find "$app" \( -iname '*whisper*' -o -iname '*.py' -o -iname '*.bin' -o -iname '*.mlmodel*' -o -iname '*.mlpackage' -o -iname '*.framework' -o -iname '*.webp' -o -iname '*.mp3' -o -iname '*.xctest' \) -print | grep .; then
  echo "Review unexpected embedded content" >&2
  exit 1
fi
links=$(otool -L "$binary")
if echo "$links" | awk '/^[[:space:]]/ && $1 !~ /^\/(System\/Library|usr\/lib)\// { print $1 }' | grep .; then
  echo "Review unexpected non-system linkage" >&2
  exit 1
fi
echo "Checked the app resources, privacy declarations, permission strings and system library paths."
