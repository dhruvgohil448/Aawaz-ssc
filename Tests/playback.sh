#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/Checks
xcrun swiftc -D PLAYBACK_CHECK -module-cache-path .build/Checks/Modules Awaaz/{Phrases,MotionTrack,Languages,ReadAloud,LanguageInput,Components}.swift Tests/Playback.swift -o .build/Checks/Playback
.build/Checks/Playback
