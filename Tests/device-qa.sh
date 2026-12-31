#!/bin/bash
# Run from the project root. Pass one or more dedicated simulator UUIDs or mac.
set -eu
if [[ $# == 0 ]]; then echo 'Usage: bash Tests/device-qa.sh mac SIMULATOR_UUID ...'; exit 2; fi
out=".build/QA-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$out"
echo "$out"
status=0
for target in "$@"; do
  options=(-collect-test-diagnostics never)
  if [[ $target == mac ]]; then
    destination="platform=macOS,arch=$(uname -m)"
    options=(CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual)
    build=RedesignMac
  else
    destination="platform=iOS Simulator,id=$target"
    build=RedesignSim
  fi
  echo "Starting $target"
  log="$out/$target.log"
  xcodebuild -project Awaaz.xcodeproj -scheme Awaaz -destination "$destination" -jobs 2 \
    -derivedDataPath ".build/$build" -parallel-testing-enabled NO -resultBundlePath "$out/$target.xcresult" \
    "${options[@]}" test >"$log" 2>&1 || status=1
  grep -E 'error:|Test Case .* (failed|passed|skipped)|TEST (FAILED|SUCCEEDED)' "$log" | cut -c1-245 || true
done
exit "$status"
