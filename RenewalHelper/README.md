# RenewalHelper for macOS

[简体中文](README.zh-Hans.md) · [RoadDial](../README.md)

RenewalHelper uses Xcode to renew the signature of the **same** development build already installed on your iPhone. It works over the local network, does not uninstall the iOS app, and does not read or regenerate Tesla keys.

![RenewalHelper sample status and controls](../docs/screenshots/renewal-helper.png)

## Set up and check

1. Keep the signed iPhoneOS `RoadDial.app` that matches the installed build and its clean source revision. A simulator app cannot be used as the baseline.
2. Copy [the example config](config.example.json) to `~/Library/Application Support/RoadDial Renewal/config.json` on your Mac. Fill in the path to the iOS project folder, signed baseline app path, signing team ID, paired device ID, and full source commit. Keep it local.
3. From this directory, run `bash build-macos.sh`. Move the resulting `build/RoadDial Renewal.app` into `~/Applications`, then open it.
4. Check wireless connectivity from the helper. Mac and iPhone must be on a reachable local network and paired with Xcode. Enable automatic renewal if you want it; do not move the app while the schedule is active.
5. A renewal can only succeed if Xcode can obtain a valid later-expiring profile. If macOS requests access to the Apple Development key, approve it yourself. A sufficiently fresh install does not need another renewal yet.

## Automatic renewal and version changes

The Mac checks at login and hourly while logged in. It only attempts automatic renewal in the last 24 hours before expiry. A sleeping Mac or unreachable iPhone can miss a check. A feature update is a separate [in-place iPhone upgrade](../docs/getting-started.md#update-a-paired-installation). Verify the new signed app, then update the helper's pinned revision and baseline. The helper rejects a mismatched installed build instead of replacing it.

Run `python3 -B -m unittest discover -p 'test_*.py'` here to test without signing or touching a device. Do not share local config, logs, or signed apps.
