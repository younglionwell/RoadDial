#!/bin/bash
# Usage: bash Tools/verify_key_upgrade.sh BASELINE_COMMIT RUNTIME_ID NEW_EVIDENCE_DIRECTORY [BASELINE_REPOSITORY]
# Creates its own empty simulator. Never accepts a destination device identifier.
set -euo pipefail
baseline_ref="${1:?pass the previous release commit}"
runtime="${2:?pass an installed iOS simulator runtime identifier}"
out="${3:?pass an unused absolute directory for the test logs and results}"
[[ "$out" = /* && ! -e "$out" && "$runtime" = com.apple.CoreSimulator.SimRuntime.iOS-* ]]
mkdir -p "$out/old" "$out/new"
project_source="$(cd "$(dirname "$0")/.." && pwd)"
repo="$(git -C "$project_source" rev-parse --show-toplevel)"
baseline_repo="${4:-$repo}"
baseline_tree="$baseline_ref"
if git -C "$baseline_repo" cat-file -e "$baseline_ref:RoadDial/RoadDial.xcodeproj/project.pbxproj" 2>/dev/null; then
    baseline_tree="$baseline_ref:RoadDial"
fi
git -C "$baseline_repo" archive "$baseline_tree" | tar -x -C "$out/old"
rsync -a --exclude .git --exclude .build --exclude DerivedData --exclude xcuserdata "$project_source/" "$out/new/"
sim="$(xcrun simctl create "RoadDial Key Upgrade $(uuidgen)" com.apple.CoreSimulator.SimDeviceType.iPhone-16-Pro "$runtime")"
trap 'xcrun simctl shutdown "$sim" >/dev/null 2>&1 || true; xcrun simctl delete "$sim" >/dev/null' EXIT
xcrun simctl boot "$sim"
xcrun simctl bootstatus "$sim" -b > "$out/boot.log"
for stage in old new; do
    project="$out/$stage"
    # Use the production app identity for both binaries on this otherwise empty simulator.
    # Only the simulator-specific demo ID override is removed from the scratch project.
    sed -i '' '/"PRODUCT_BUNDLE_IDENTIFIER\[sdk=iphonesimulator\*\]" = com.roaddial.local.quietorbit;/d' "$project/RoadDial.xcodeproj/project.pbxproj"
    cat "$project_source/Tools/KeyUpgradeProbe.swift" >> "$project/Tests/SpeedFeedTests.swift"
    if [[ "$stage" = old ]]; then method=testSeedOldBuild; else method=testReadExistingItemAfterUpgrade; fi
    xcodebuild test -project "$project/RoadDial.xcodeproj" -scheme RoadDial \
        -destination "platform=iOS Simulator,id=$sim" -parallel-testing-enabled NO \
        -derivedDataPath "$out/build-$stage" -resultBundlePath "$out/$stage.xcresult" \
        -only-testing:"RoadDialTests/InPlaceKeyUpgradeTests/$method" > "$out/$stage.log" 2>&1
    grep -Fq "InPlaceKeyUpgradeTests $method]' passed" "$out/$stage.log"

done

echo 'PASS: in-place upgrade retained its sandbox data, original Keychain item, public identity, saved vehicle and reconnect preference.'
