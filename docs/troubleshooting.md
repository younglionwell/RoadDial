# Troubleshooting

[简体中文](zh-Hans/troubleshooting.md) · [Home](../README.md)

| What you see | What to check while parked |
| --- | --- |
| Cannot find or connect to the car | Confirm Bluetooth is on and permitted in iPhone Settings. Wake the car, move closer, unlock the phone, then retry with the saved key. |
| Key request sent but not verified | Confirm it on the Tesla touchscreen with an authorized card. In RoadDial, verify the existing key before requesting another one. |
| Vehicle connected, some values missing | A BLE session can succeed even if a field is unsupported, absent or stale. Check the selected source first, then consult [Compatibility](compatibility.md). |
| Song and artist shown, no progress bar | Try one normal track, not live radio. The bar needs both elapsed time and duration for the same track. If both are valid but the unit is unknown, the bar appears without numeric time labels. |
| Destination name shown, no pin or map | A destination name does not establish a coordinate. The app will not plot a coordinate with an unverified datum. If live tiles are temporarily unavailable, the trip text can remain visible. |
| App no longer opens or reconnect fails after an upgrade | Check whether the development profile expired. Re-sign and install over the existing version with the same identity. Do not delete the app or the car's key as a first step. |

## Collect a minimal report

State the app version/build, iOS version, Tesla model and region, relevant firmware if known, source (Demo, Phone GPS, or Tesla BLE), and what should have happened. On a connected Mac, Console can filter the iPhone's messages by subsystem `com.roaddial.dashboard`, category `Media` or `Navigation`. The media diagnostics record timing field presence and progress availability, not titles or the raw times. Review screenshots and any log excerpts before sharing. Remove identifiers, precise locations, contact details, credentials and keys. See [security reporting](../SECURITY.md) if the issue involves exposure or access control.
