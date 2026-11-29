# Architecture

[Home](../README.md) · [Contributing](../CONTRIBUTING.md)

## Components

| Component | Responsibility |
| --- | --- |
| [iOS app](../RoadDial/App/) | SwiftUI dashboard, CoreBluetooth transport, source selection, and MapKit rendering. |
| [Core](../RoadDial/Core/) | Reading freshness, field validation, unit conversion, and presentation state. |
| [Vehicle monitor](../RoadDial/Monitor/) | Go bridge using the pinned Tesla vehicle-command SDK. Confirms the Vehicle Monitor role and requests supported BLE state. |
| [RenewalHelper](../RenewalHelper/) | Separate macOS tool. Checks signing identity and can renew the same development build over the local network. It does not handle Tesla credentials. |

## Live data path

The iPhone talks to the vehicle over BLE. The Go monitor verifies the read-only role and reports state to Swift. The main DriveState polling loop and optional data requests are scheduled separately. Optional reads are bounded, and a timed-out transfer cannot let a newer frame overtake a pending physical write. Swift checks freshness and merges supported fields into the dashboard. Demo and iPhone GPS are separate sources, not fallbacks for missing Tesla data.

A short loss of the same verified vehicle can preserve the previous presentation for up to 10 seconds. New validated fields replace corresponding held values; the timer is not extended by retries. An explicit disconnect or another vehicle must not inherit held data. Map rendering keeps the last complete frame visible while a separate view renders an update, so partial renders are not displayed as complete frames.

## Navigation and media

Trip summary fields may come from Tesla BLE. The ETA is inferred from reported remaining time, when available. Destination coordinates from BLE are not plotted unless their datum is verified. RoadDial does not receive a Tesla route polyline. System MapKit can fetch map tiles; only Demo uses the attributed offline map. The bundled demo SVG is sufficient to build, and its extraction tool documents the source transformation.

Track metadata and time are from separate packets. RoadDial requires a coherent, fresh sample for the same identity before it draws a ratio. It does not infer a time unit from magnitude or borrow the unit declared for a different Tesla API. Known live radio sources do not display a track progress bar.

## Local data and boundaries

The approved private vehicle key stays in the device's Keychain. Upgrades and reconnection reuse that credential and saved vehicle identity. Only the deliberate enrollment flow can create a key when no key is available. Neither a normal BLE session nor the demo needs a RoadDial backend. Apple's normal services may be involved in map tiles, signing, or provisioning. For disclosure, see [Security and privacy](../SECURITY.md). For behavior that has and has not been validated on real hardware, see [Compatibility](compatibility.md).
