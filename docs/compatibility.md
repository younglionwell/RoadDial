# Features and compatibility

[简体中文](zh-Hans/compatibility.md) · [Home](../README.md)

Real-car checks have been limited to a China-market refreshed Model 3. They do not certify other models, firmware, regions, or media sources. An observed field on one car is not a promise that the field is always available.

| Feature | Source | What to expect |
| --- | --- | --- |
| Vehicle speed, gear, energy, and body status | Tesla BLE | Real-car use has been observed on the test Model 3. Individual fields such as odometer, closures and steering-wheel heat are shown only when the vehicle reports them. |
| Media title and artist | Tesla BLE | Observed on the test Model 3. Availability can vary with the media source. |
| Media progress | Tesla BLE | Simulator and tests cover the display. It needs fresh elapsed and total values for the same track. The real car's timing fields are not yet verified. No progress is inferred from the title. |
| Active destination, remaining distance and ETA | Tesla BLE | Destination text was observed. Other fields depend on the vehicle's reply. ETA is derived from remaining time when present. An unverified destination coordinate is not plotted. |
| Vehicle position and map | Tesla BLE and system MapKit | Live mapping depends on a verified coordinate and system map availability. The offline demo map is for Demo only. |
| Phone speed | iPhone GPS | Separate source. It supplies phone speed, not Tesla gear, status or navigation. |
| Tesla route line, turn-by-turn instructions, vehicle commands | Not supported | No vehicle route mirroring, Fleet API setup, or lock/unlock commands. |

When the same verified vehicle briefly disconnects, the dashboard can retain the last usable display for up to 10 seconds and replace fields as fresh data arrives. It does not substitute simulator data into a live connection.
