# Connect a vehicle

[简体中文](zh-Hans/vehicle-connection.md) · [Home](../README.md)

## First connection

1. Park the vehicle. Keep it awake and have an authorized Tesla key card available. On iPhone, turn on Bluetooth and allow RoadDial to use it when prompted.
2. Choose **Connect vehicle** on the welcome screen, or **Connect read-only** from settings. Enter the vehicle VIN in the app. Do not put it in a public issue.
3. Choose **Request read-only key**. Confirm the request in the car with the key card as instructed on the touchscreen. A request alone does not pair the car.
4. Return to RoadDial and verify read-only access. The app checks the Vehicle Monitor role before accepting vehicle data.
5. Look for **Vehicle connected** and a live parked reading. **Waiting for vehicle data** means permission or transport is not the same as having a fresh speed sample.

## Reconnect to a saved vehicle

Open the app near the same car. If automatic reconnect is enabled, RoadDial attempts to reuse the saved key. If not, choose **Connect read-only** and use the saved key. Manually disconnecting does not delete the key and stops automatic retries for that app session. Do not request another key just to troubleshoot a timeout.

See [Troubleshooting](troubleshooting.md) for Bluetooth permissions, missing readings, and upgrade problems.
