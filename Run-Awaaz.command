#!/bin/bash
# Local Mac build. No downloads, admin privileges or system settings changes.
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Darwin ]]; then
    echo "Open this launcher on your Mac."
    exit 1
fi
if [[ ! -f Awaaz.xcodeproj/project.pbxproj || ! -d Awaaz/Media ]]; then
    echo "Keep the launcher beside Awaaz.xcodeproj and the Awaaz source folder."
    exit 1
fi
if [[ -z "${DEVELOPER_DIR:-}" ]] && [[ "$(xcode-select -p 2>/dev/null || true)" == *CommandLineTools* ]] && [[ -d /Applications/Xcode.app/Contents/Developer ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
if ! xcrun --sdk macosx --find swiftc >/dev/null 2>&1; then
    echo "Install Xcode or the Apple Command Line Tools and run this launcher again."
    exit 1
fi
echo "Building Awaaz for this Mac…"
build="$PWD/.build"
if xcrun --find xcodebuild >/dev/null 2>&1 && [[ -d "${DEVELOPER_DIR:-$(xcode-select -p)}/Platforms/MacOSX.platform" ]]; then
    xcrun xcodebuild -quiet -project Awaaz.xcodeproj -scheme Awaaz \
        -configuration Debug -destination "platform=macOS,arch=$(uname -m)" \
        -derivedDataPath "$build" CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual build
    app="$build/Build/Products/Debug/Awaaz.app"
else
    echo "Open the project with Xcode 26 or newer."
    exit 1
fi
open "$app"
