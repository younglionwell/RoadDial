# Contributing to RoadDial

[简体中文](docs/zh-Hans/contributing.md) · [Home](README.md)

Start with a focused change. In an issue, describe the environment, expected behavior, actual behavior, and a short sequence to reproduce it. Use [security reporting](SECURITY.md) for vulnerabilities. Do not post VINs, keys, signing files, private addresses, or unredacted logs.

## Build and test

On macOS, use Xcode with an installed iOS simulator, Go 1.23 or newer, and Python 3 for helper tests. See [Getting started](docs/getting-started.md) for the project, scheme, and simulator demo. Go dependencies are pinned in the module files; a first build may need to download dependencies.

Run from the repository root:

```sh
(cd RoadDial && swift test)
(cd RoadDial/Monitor && go test ./...)
(cd RoadDial/Tools/wiretest && go test ./...)
(cd RoadDial/Feasibility && python3 -B -m unittest discover -p 'test_*.py')
(cd RenewalHelper && python3 -B -m unittest discover -p 'test_*.py')
```

For Xcode tests, choose an available simulator from `xcrun simctl list devices available`. Set `ROADDIAL_SIM_ID` to its ID before running:

```sh
xcodebuild test -project RoadDial/RoadDial.xcodeproj -scheme RoadDial \
  -destination "platform=iOS Simulator,id=$ROADDIAL_SIM_ID" \
  -parallel-testing-enabled NO
```

The UI tests use simulated vehicle inputs. Run a separate parked hardware check when changing BLE behavior or claiming real-car support. See [Architecture](docs/architecture.md) for the boundary between the app, Go monitor, and macOS helper.

## Verify an in-place upgrade

Run the isolated simulator test before delivering an upgrade candidate. Set `PREVIOUS_RELEASE_COMMIT` to the installed build's source revision and `IOS_SIM_RUNTIME` to an installed runtime identifier from `xcrun simctl list runtimes`. Use a new result directory each time. For a baseline in a separate checkout, pass that checkout path as the optional fourth argument.

```sh
bash RoadDial/Tools/verify_key_upgrade.sh \
  "$PREVIOUS_RELEASE_COMMIT" "$IOS_SIM_RUNTIME" /tmp/RoadDial-Upgrade-Run
```

Before a physical install, compare the previous and candidate **signed iPhone** apps:

```sh
python3 RoadDial/Tools/check_upgrade_identity.py "$OLD_SIGNED_APP" "$NEW_SIGNED_APP"
```

A simulator result does not validate device signing. If the identity or Keychain groups do not match, stop and fix the signing configuration. Never delete the old app or issue a replacement key merely to get an upgrade to install. See [RoadDial agent guidance](RoadDial/AGENTS.md) for the storage invariants.

## Open a pull request

- Explain the expected user-visible change and which sources or devices it affects.
- List the tests actually run. Separate simulator evidence from real-car observations.
- Update the matching English and Simplified Chinese user guides when behavior or setup changes.
- Keep third-party attribution and use synthetic, landscape screenshots without personal metadata. Never commit local signing configuration, certificates, device IDs, or logs.
