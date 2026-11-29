# Changelog

This file describes development builds. Entries do not imply an App Store release. For tested features and caveats, see [Compatibility](docs/compatibility.md).

## Unreleased

- Reorganized bilingual user guides and added contribution, troubleshooting, and security reporting instructions. No app behavior changed.

## 1.5 (8)

- Shows music progress for a valid elapsed and duration pair without assuming seconds or milliseconds. Numeric time labels still require a known unit.
- Adds on-device diagnostics for timing-field presence and progress availability without logging track names or raw durations.

## 1.5 (7)

- Keeps the last complete map visible while the next view renders.
- Retains brief continuity for the same verified vehicle during a transient disconnect. Unverified destination coordinates are not drawn.

## 1.5 (6)

- Provides a read-only pairing guide, parked and navigation demo scenes, and reuse of a previously saved Vehicle Monitor key.
- Mac RenewalHelper can renew the same signed development build without uninstalling the phone app.
