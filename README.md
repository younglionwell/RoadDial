# RoadDial

[简体中文](README.zh-Hans.md)

RoadDial is a read-only Tesla dashboard for iPhone. It reads supported vehicle data over Bluetooth Low Energy (BLE) with an approved Vehicle Monitor key. No Tesla account sign-in or RoadDial server is required for the Bluetooth connection.

![RoadDial landscape dashboard in navigation demo mode, with an offline map and a music progress bar](docs/screenshots/roaddial-navigation.png)

*Simulator demo. The speed, vehicle state, route summary, and music are sample data. [Offline map attribution](THIRD_PARTY_NOTICES.md#offline-demonstration-map).*

## Start here

- **Try it without a car:** [Run the simulator demo](docs/getting-started.md).
- **Use it with a car:** [Install on iPhone](docs/getting-started.md#install-on-iphone), then [connect while parked](docs/vehicle-connection.md).
- **See what you can expect:** [Features and compatibility](docs/compatibility.md).
- **Keep a development build installed:** [RenewalHelper](RenewalHelper/README.md) is an optional Mac tool for renewing the signature of the same installed build.
- **Build or contribute:** [Contributing](CONTRIBUTING.md) · [Architecture](docs/architecture.md) · [Changelog](CHANGELOG.md)

RoadDial does not control the car, mirror Tesla navigation, or replace the vehicle's own instruments. Set it up while parked. For connection or display issues, see [Troubleshooting](docs/troubleshooting.md).

## Roadmap (if I can find the time 😄)

- **Release on the App Store:** Make RoadDial easier to install without building it yourself or renewing a development signature.
- **Reconnect when you get in, see a trip recap when you arrive:** Reuse the existing Bluetooth pairing and, when the data is available, show distance and battery change in a recap stored on the phone.
- **Follow the Tesla navigation:** Keep the destination, distance remaining, and ETA in sync with the car; consider drawing the route itself only if the car's selected route can be read and verified.

RoadDial is free and open source. I'll consider making time for these updates if car owners try it, share feedback, or [buy me a coffee](DONATE.md). If it's just me for now, I'll happily keep using it myself. ☕

## License

[Apache License 2.0](LICENSE) covers RoadDial's own source. See [third-party notices](THIRD_PARTY_NOTICES.md) for dependencies and map data. RoadDial is independent of Tesla and Apple.

[Support RoadDial](DONATE.md) · [Security and privacy reporting](SECURITY.md)
