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
if [[ ! -f Vendor/whisper.xcframework/Info.plist || ! -f Awaaz/Media/whisper-small.bin ]]; then
    echo "Run bash Tools/setup.sh in the project folder before the first build."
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
    # Command Line Tools can also build this native app with the macOS 14+ SDK.
    app="$build/Local/Awaaz.app"
    mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$build/Local/Awaaz.iconset"
    xcrun --sdk macosx swiftc -parse-as-library -swift-version 5 \
        -target "$(uname -m)-apple-macosx14.0" -module-name Awaaz \
        -F Vendor/whisper.xcframework/macos-arm64_x86_64 -framework whisper -Xlinker -rpath -Xlinker @executable_path/../Frameworks Awaaz/*.swift -o "$app/Contents/MacOS/Awaaz"
    mkdir -p "$app/Contents/Frameworks"
    cp -R Vendor/whisper.xcframework/macos-arm64_x86_64/whisper.framework "$app/Contents/Frameworks/"
    /usr/bin/codesign --force --sign - "$app/Contents/Frameworks/whisper.framework"
    cp -R Awaaz/Media "$app/Contents/Resources/"
    cp Mac/Info.plist "$app/Contents/Info.plist"
    for size in 16 32 128 256 512; do
        src="Awaaz/Assets.xcassets/AppIcon.appiconset/Mac-${size}"
        dest="$build/Local/Awaaz.iconset/icon_${size}x${size}"
        cp "$src-1x.png" "$dest.png"
        cp "$src-2x.png" "$dest@2x.png"
    done
    /usr/bin/iconutil -c icns "$build/Local/Awaaz.iconset" -o "$app/Contents/Resources/Awaaz.icns"
    /usr/bin/codesign --force --sign - "$app"
fi
if [[ ! -x "$app/Contents/MacOS/Awaaz" || ! -f "$app/Contents/Resources/Media/m000.webp" ]]; then
    echo "The Mac build was incomplete. Open Awaaz.xcodeproj in Xcode to inspect it."
    exit 1
fi
echo "Opening Awaaz…"
open "$app"
