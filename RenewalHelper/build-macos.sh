#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
APP="$PWD/build/RoadDial Renewal.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
xcrun swiftc -swift-version 5 -parse-as-library RenewalApp.swift -o "$APP/Contents/MacOS/RoadDialRenewal"
cp renewal.py "$APP/Contents/Resources/renewal.py"
python3 - "$APP/Contents/Info.plist" <<'PY'
import plistlib,sys
with open(sys.argv[1],"wb") as f:
 plistlib.dump(dict(CFBundleDevelopmentRegion="zh-Hans",CFBundleExecutable="RoadDialRenewal",CFBundleIdentifier="com.roaddial.local.renewal.app",CFBundleName="RoadDial Renewal",CFBundleDisplayName="RoadDial 续签助手",CFBundlePackageType="APPL",CFBundleShortVersionString="1.0",CFBundleVersion="1",NSHighResolutionCapable=True,LSMinimumSystemVersion="13.0"),f)
PY
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"
printf '%s\n' "$APP"
