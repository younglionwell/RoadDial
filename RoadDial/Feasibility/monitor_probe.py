"""Bounded Mac-side Vehicle Monitor experiment using Tesla vehicle-command v0.4.1."""
import argparse
import base64
import datetime as dt
import getpass
import json
import math
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

KEY_NAME = "RoadDial.VehicleMonitor.1"
# DER SubjectPublicKeyInfo prefix for an uncompressed secp256r1 public point.
P256_SPKI = bytes.fromhex("3059301306072a8648ce3d020106082a8648ce3d030107034200")


def point_hex(pem):
    lines = pem.strip().splitlines()
    if lines[:1] != ["-----BEGIN PUBLIC KEY-----"] or lines[-1:] != ["-----END PUBLIC KEY-----"]:
        raise ValueError("Expected the SDK's public-key PEM.")
    der = base64.b64decode("".join(lines[1:-1]), validate=True)
    if len(der) != len(P256_SPKI) + 65 or not der.startswith(P256_SPKI + b"\x04"):
        raise ValueError("Unexpected public-key format.")
    return der[len(P256_SPKI):].hex()


def roles_for_key(slots, point):
    rows = (line.split() for line in slots.splitlines())
    return [row[1] for row in rows if len(row) >= 2 and row[0].lower() == point]


def drive_fields(payload, now):
    drive = payload.get("driveState") if isinstance(payload, dict) else None
    if not isinstance(drive, dict):
        return "Unavailable • drive state missing"
    stamp = drive.get("timestamp")
    if not isinstance(stamp, str):
        return "Unavailable • vehicle timestamp missing"
    try:
        # Python 3.9 accepts microseconds, while protobuf JSON can emit nanoseconds.
        micros = re.sub(r"(\.\d{6})\d{3}Z$", r"\1Z", stamp)
        measured = dt.datetime.fromisoformat(micros.replace("Z", "+00:00"))
        age = (now - measured).total_seconds()
    except (ValueError, TypeError):
        return "Unavailable • invalid timestamp"
    if not 0 <= age <= 3:
        return "Stale • speed and gear unavailable"
    speed = drive.get("speedFloat", drive.get("speed"))
    if type(speed) not in (float, int) or not math.isfinite(speed) or speed < 0:
        return "Unavailable • speed field missing or invalid"
    shift = drive.get("shiftState", {})
    gears = [gear for gear in ("P", "R", "N", "D") if isinstance(shift, dict) and isinstance(shift.get(gear), dict)]
    gear = gears[0] if len(gears) == 1 else "unavailable"
    return f"Vehicle Monitor • {stamp} • speed {speed:g} (raw) • gear {gear}"


def tool(args, env, stage):
    try:
        result = subprocess.run(args, env=env, capture_output=True, text=True, timeout=25, check=False)
    except subprocess.TimeoutExpired as error:
        raise RuntimeError(f"{stage} timed out. No current reading.") from error
    if result.returncode:
        # SDK output can contain VIN, coordinates, destination or unrelated public keys.
        raise RuntimeError(f"{stage} failed (SDK exit {result.returncode}). No current reading.")
    return result.stdout


def run(mode):
    if sys.platform != "darwin":
        raise RuntimeError("This keychain-backed probe runs on macOS.")
    ctl = shutil.which("tesla-control")
    keygen = shutil.which("tesla-keygen")
    if not ctl or not keygen:
        raise RuntimeError("Build the two Tesla SDK utilities as described in README.md.")
    vin = getpass.getpass("Owner's parked car VIN (hidden): ").strip().upper()
    if re.fullmatch(r"[A-HJ-NPR-Z0-9]{17}", vin) is None:
        raise ValueError("Invalid VIN.")
    env = {k: v for k, v in os.environ.items() if not k.startswith("TESLA_")}
    env.update(TESLA_VIN=vin, TESLA_KEYRING_TYPE="keychain", TESLA_KEY_NAME=KEY_NAME)
    public_pem = tool([keygen, "create"], env, "RoadDial keychain access")
    point = point_hex(public_pem)
    fixed = [ctl, "-ble", "-disable-session-cache", "-connect-timeout", "12s", "-command-timeout", "6s"]
    roles = roles_for_key(tool(fixed + ["list-keys"], env, "Checking enrolled role"), point)
    if roles and roles != ["ROLE_VEHICLE_MONITOR"]:
        raise RuntimeError("The RoadDial key has an unexpected role. Test stopped.")
    if mode == "enroll":
        if roles:
            print("Vehicle Monitor key already enrolled.")
            return
        if input("Parked owner: type MONITOR to request Vehicle Monitor enrollment: ") != "MONITOR":
            return
        with tempfile.TemporaryDirectory() as folder:
            pub = Path(folder) / "monitor-public.pem"
            pub.write_text(public_pem, encoding="ascii")
            tool(fixed + ["add-key-request", str(pub), "vehicle_monitor", "cloud_key"], env, "Owner enrollment request")
        print("Request transmitted. Confirm the monitor key with the card and vehicle UI while parked. Then run read.")
        return
    if not roles:
        raise RuntimeError("No approved RoadDial Vehicle Monitor key on this car.")
    data = tool(fixed + ["-domain", "INFOTAINMENT", "state", "drive"], env, "Drive-state read")
    print(drive_fields(json.loads(data), dt.datetime.now(dt.timezone.utc)))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=("enroll", "read"))
    try:
        run(parser.parse_args().mode)
    except (ValueError, RuntimeError, OSError, EOFError) as error:
        sys.exit(str(error))
