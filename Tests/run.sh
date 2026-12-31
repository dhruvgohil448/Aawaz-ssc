#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/Checks
ln -sfn "$PWD/Awaaz/Media" .build/Checks/Media
xcrun swiftc -module-cache-path .build/Checks/Modules Awaaz/Phrases.swift Awaaz/MotionTrack.swift Awaaz/Languages.swift Awaaz/SignMatcher.swift Tests/main.swift -o .build/Checks/TranslationTests
.build/Checks/TranslationTests
