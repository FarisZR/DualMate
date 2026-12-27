#!/usr/bin/env bash
# Run the Dart services on Linux and render their offline state in SwiftUI.
# isim emulates the system controls. Verify final appearance in Apple Simulator.
set -euo pipefail
cd "$(dirname "$0")/.."
output="$PWD/build/ios-preview"
app="$output/DualMatePreview.app"
mkdir -p "$app"
export CAMPUS_SNAPSHOTS="$app/states.json" ISIM_OS_VERSION=26
flutter test --dart-define=PERF_TEST_OFFLINE_FIXTURES=true \
  --dart-define=ICAL_URL=https://example.org/sample.ics test/native/ios/campus_bridge_test.dart

cat >"$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>DualMatePreview</string>
  <key>CFBundleIdentifier</key><string>com.fariszr.dualmate.preview</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>MinimumOSVersion</key><string>17.0</string>
  <key>UILaunchScreen</key><dict/>
</dict></plist>
PLIST
cp -r ios/Runner/{de,en}.lproj "$app/"
# Let isim cc pick LLVM's Darwin linker. Swift's bundled lld rejects iOS.
isim swiftc -Onone -wmo -emit-object -parse-as-library \
  ios/Runner/{CampusModels,CampusService,*View}.swift ios/Preview/Preview.swift -o "$output/Campus.o"
isim cc "$output/Campus.o" -framework Foundation -framework UIKit -lswiftSwiftUI -o "$app/DualMatePreview"
for screen in Schedule Canteen Grades Dates Settings; do
  ISIM_DATA="$output/device-$screen" isim preview "$app" "$screen" -o "$output/$screen.png" &
  pids+=("$!")
done
for pid in "${pids[@]}"; do wait "$pid"; done
