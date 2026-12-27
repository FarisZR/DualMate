#!/usr/bin/env bash
# Run the Dart services on Linux and render their offline state in SwiftUI.
# isim emulates the system controls. Verify final appearance in Apple Simulator.
set -euo pipefail
cd "$(dirname "$0")/.."
output="$PWD/build/ios-preview"
project="$output/Campus"
mkdir -p "$output"
export CAMPUS_SNAPSHOTS="$output/states.json" ISIM_OS_VERSION=26
if [[ ${1:-} == --reuse-data && -s "$CAMPUS_SNAPSHOTS" ]]; then
  echo "Reusing $CAMPUS_SNAPSHOTS"
else
  flutter test --dart-define=PERF_TEST_OFFLINE_FIXTURES=true \
    --dart-define=ICAL_URL=https://example.org/sample.ics test/native/ios/campus_bridge_test.dart
fi
[[ ${1:-} != --reuse-data ]] || shift

# The generated project uses synchronized groups and isim's Darwin linker.
# Keep it outside the shipping workspace so the replay can never be archived.
if [[ ! -d "$project/Campus.xcodeproj" ]]; then
  (cd "$output" && isim new Campus --tests)
fi
# Replace just the generated source groups. Preserve the incremental build.
rm -rf "$project/Campus" "$project/CampusUITests"
mkdir "$project/Campus"
cp -pr ios/Runner/{CampusModels,CampusService,*View}.swift ios/Runner/{en,de}.lproj \
  ios/Preview/Preview.swift "$CAMPUS_SNAPSHOTS" "$project/Campus/"
cp -pr ios/CampusUITests "$project/"
version=$(sed -n 's/^version: \([^+]*\).*/\1/p' pubspec.yaml)
cd "$project"
settings=(-project Campus.xcodeproj -scheme Campus "MARKETING_VERSION=$version")
if [[ ${1:-} == --test ]]; then
  shift
  export ISIM_DATA="$output/test-device"
  exec isim test "${settings[@]}" -only-testing:CampusUITests OTHER_SWIFT_FLAGS=-DISIM \
    -resultBundlePath "$output/results" "$@"
fi
isim build "${settings[@]}"
for screen in Schedule AccessibleSchedule Canteen Grades Dates Settings; do
  ISIM_DATA="$output/device-$screen" isim preview build/Campus.app "$screen" "$@" -o "$output/$screen.png" &
  pids+=("$!")
done
for pid in "${pids[@]}"; do wait "$pid"; done
