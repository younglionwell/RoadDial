# Getting started

[简体中文](zh-Hans/getting-started.md) · [Home](../README.md)

## Try the simulator demo

1. On a Mac, install Xcode and an iOS simulator runtime. Install Go 1.23 or newer and check that `go version` works. The first build may download the pinned Go dependencies. Development builds have been tested with Xcode 27.2.
2. From the repository root, open `RoadDial/RoadDial.xcodeproj`. Select the **RoadDial** scheme and an iPhone simulator. Run with **⌘R**.
3. On the welcome screen, choose **View demo**. Use the gear icon to switch between the parked and navigation scenes. Rotate the simulator to landscape for the dashboard shown in the README.

**Check:** The demo label is visible. Choosing Demo does not scan for a real car. The simulator validates layout and sample behavior, not BLE hardware access.

![Parked dashboard in simulator demo mode](screenshots/roaddial-parked.png)

## Install on iPhone

The project targets iOS 17 or later. These instructions are for a development build from source.

1. Connect an unlocked iPhone to your Mac with a data cable. Trust the Mac and enable [Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device).
2. In Xcode, sign in under **Settings → Apple Accounts**. In the RoadDial target's **Signing & Capabilities**, select your team and use automatic signing.
3. Choose your physical iPhone as the run destination and press **⌘R**. Only on a first install, if the default bundle ID is unavailable, choose a unique ID. Do not change it for an upgrade of a paired installation.
4. Launch RoadDial. Try Demo first or [set up the read-only connection](vehicle-connection.md) while parked.

## Update a paired installation

Install over the existing app on the same iPhone. Keep the signing team, app identifier prefix, bundle ID, and Keychain access groups unchanged. Do not uninstall or create a replacement key to fix signing. Follow the [upgrade verification](../CONTRIBUTING.md#verify-an-in-place-upgrade) before installing a signed replacement.

An expired development profile requires re-signing with the same identity. The optional [RenewalHelper](../RenewalHelper/README.md) renews the same installed version and does not install feature updates.
