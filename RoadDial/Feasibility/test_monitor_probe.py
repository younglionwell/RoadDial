import datetime as dt
import unittest
from unittest.mock import patch
import monitor_probe
from monitor_probe import drive_fields, roles_for_key


class ProbeTests(unittest.TestCase):
    now = dt.datetime(2026, 1, 1, tzinfo=dt.timezone.utc)
    timestamp = "2026-01-01T00:00:00Z"

    def test_zero_is_present_and_gear_optional(self):
        value = drive_fields({"driveState": {"timestamp": self.timestamp, "speed": 0}}, self.now)
        self.assertIn("speed 0 (raw)", value)
        self.assertIn("gear unavailable", value)

    def test_prefers_float_and_reads_explicit_gear(self):
        drive = dict(timestamp=self.timestamp, speed=2, speedFloat=2.5, shiftState={"D": {}})
        self.assertIn("speed 2.5 (raw) • gear D", drive_fields({"driveState": drive}, self.now))

    def test_missing_bad_and_future_values_hidden(self):
        for value in (None, -1, float("nan"), True):
            drive = {"timestamp": self.timestamp, "speed": value}
            self.assertTrue(drive_fields({"driveState": drive}, self.now).startswith("Unavailable"))
        self.assertTrue(drive_fields({}, self.now).startswith("Unavailable"))
        drive = {"timestamp": self.timestamp, "speed": 57, "shiftState": {"D": {}}}
        for delta in (-1, 3.01):
            line = drive_fields({"driveState": drive}, self.now + dt.timedelta(seconds=delta))
            self.assertNotIn("57", line)
            self.assertNotIn("gear D", line)

    def test_role_is_bound_to_exact_public_point(self):
        rows = "04bb ROLE_VEHICLE_MONITOR KEY_FORM_FACTOR_CLOUD_KEY\n04aa ROLE_DRIVER KEY_FORM_FACTOR_IOS_DEVICE"
        self.assertEqual(roles_for_key(rows, "04aa"), ["ROLE_DRIVER"])
        self.assertEqual(roles_for_key(rows, "04bb"), ["ROLE_VEHICLE_MONITOR"])
        self.assertEqual(roles_for_key(rows, "04"), [])

    def test_protobuf_nanoseconds_on_python_39(self):
        drive = {"timestamp": "2026-01-01T00:00:00.123456789Z", "speedFloat": 4.5}
        now = self.now + dt.timedelta(seconds=1)
        self.assertIn("speed 4.5 (raw)", drive_fields({"driveState": drive}, now))

    def test_malformed_response_has_no_speed_or_gear(self):
        for response in (None, [], {"driveState": None}, {"driveState": []}):
            self.assertTrue(drive_fields(response, self.now).startswith("Unavailable"))
        drive = {"timestamp": self.timestamp, "speed": 0, "shiftState": {"D": None}}
        self.assertIn("gear unavailable", drive_fields({"driveState": drive}, self.now))

    def exercise_read(self, role):
        calls = []

        def fixture_tool(args, env, stage):
            calls.append(args)
            self.assertEqual(env["TESLA_KEY_NAME"], monitor_probe.KEY_NAME)
            if args == ["tesla-keygen", "create"]:
                return "synthetic public-key PEM"
            if args[-1] == "list-keys":
                return "04test " + role + " KEY_FORM_FACTOR_CLOUD_KEY"
            if args[-4:] == ["-domain", "INFOTAINMENT", "state", "drive"]:
                return '{"driveState": {}}'
            self.fail("Unexpected SDK operation: " + str(args))

        with patch.object(monitor_probe.sys, "platform", "darwin"), \
             patch.object(monitor_probe.shutil, "which", side_effect=lambda name: name), \
             patch.object(monitor_probe.getpass, "getpass", return_value="A" * 17), \
             patch.object(monitor_probe, "point_hex", return_value="04test"), \
             patch.object(monitor_probe, "tool", side_effect=fixture_tool), \
             patch("builtins.print"):
            if role == "ROLE_VEHICLE_MONITOR":
                monitor_probe.run("read")
            else:
                with self.assertRaisesRegex(RuntimeError, "unexpected role"):
                    monitor_probe.run("read")
        return calls

    def test_read_refuses_an_elevated_role(self):
        calls = self.exercise_read("ROLE_DRIVER")
        self.assertEqual(len(calls), 2)
        self.assertEqual(calls[-1][-1], "list-keys")

    def test_monitor_read_uses_only_ble_drive_state(self):
        calls = self.exercise_read("ROLE_VEHICLE_MONITOR")
        self.assertEqual(len(calls), 3)
        self.assertEqual(calls[-1], [
            "tesla-control", "-ble", "-disable-session-cache", "-connect-timeout", "12s",
            "-command-timeout", "6s", "-domain", "INFOTAINMENT", "state", "drive"
        ])
