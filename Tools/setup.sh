#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p Vendor .build
work=$(mktemp -d .build/setup.XXXXXX)
trap 'rm -rf "$work"' EXIT
verify() {
    printf '%s  %s\n' "$1" "$2" | shasum -a 256 -c -
}
if [[ ! -f Vendor/whisper.xcframework/Info.plist ]]; then
    curl -fL --retry 3 https://github.com/ggml-org/whisper.cpp/releases/download/b5907/whisper-b5907-xcframework.zip -o "$work/framework.zip"
    verify 2482ad38f3c8f25a0521d284c9ad3e5838aaa812f57c936f32624b9b7b1bc36c "$work/framework.zip"
    unzip -q "$work/framework.zip" -d "$work"
    ditto "$work/build-apple/whisper.xcframework" Vendor/whisper.xcframework
fi
model=Awaaz/Media/whisper-small.bin
hash=ae85e4a935d7a567bd102fe55afc16bb595bdb618e11b2fc7591bc08120411bb
if [[ -f "$model" ]]; then
    verify "$hash" "$model"
else
    curl -fL --retry 3 https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small-q5_1.bin -o "$work/model"
    verify "$hash" "$work/model"
    mv "$work/model" "$model"
fi
