import datetime as dt
import pathlib
import tempfile
import unittest
from unittest.mock import patch, call
import renewal as r

class RenewalTests(unittest.TestCase):
    def setUp(self):
        self.at = r.parse("2026-12-04T12:00:00+00:00")
        self.old = self.at + dt.timedelta(hours=18)
        self.new = self.at + dt.timedelta(days=7)
        self.p = {"TeamIdentifier":[r.TEAM], "Entitlements":{"application-identifier":r.TEAM+"."+r.BUNDLE,
                  "get-task-allow":True}, "ProvisionedDevices":[r.DEVICE], "LocalProvision":True}
        self.app = pathlib.Path("/test/RoadDial.app")
        paths = patch.multiple(r, REPO=pathlib.Path("/test/repo"), BASE=self.app)
        paths.start()
        self.addCleanup(paths.stop)

    def test_wrong_target_or_type(self):
        self.assertTrue(r.matches(self.p))
        for fields in ({"ProvisionedDevices":[]}, {"TeamIdentifier":["wrong"]},
                       {"LocalProvision":False}, {"Entitlements":{}}):
            self.assertFalse(r.matches({**self.p,**fields}))

    def test_not_due_no_device_or_signing(self):
        with patch.object(r,"receipt",return_value={}), patch.object(r,"now",return_value=self.at), \
             patch.object(r,"installed_expiry",return_value=self.new), patch.object(r,"check_phone") as phone, \
             patch.object(r,"build") as build:
            self.assertIn("Not due",r.renew(True))
            phone.assert_not_called()
            build.assert_not_called()

    def test_backoff(self):
        with patch.object(r,"receipt",return_value={"attempt":self.at.isoformat()}), \
             patch.object(r,"now",return_value=self.at), patch.object(r,"installed_expiry",return_value=self.old), \
             patch.object(r,"check_phone") as phone:
            self.assertIn("Waiting before retry",r.renew(True))
            phone.assert_not_called()

    def test_phone_requires_wireless_and_correct_version(self):
        for answer, words in [
             ([{"connectionProperties":{"transportType":"wired"}}],"local network"),
             ([{"connectionProperties":{"transportType":"localNetwork"}},{"apps":[]}],"configured RoadDial")]:
            with patch.object(r,"dev",side_effect=answer):
                with self.assertRaisesRegex(r.Blocked,words):
                    r.check_phone()

    def test_checks_identity_before_reading_candidate_profile(self):
        with tempfile.TemporaryDirectory() as d:
            app=pathlib.Path(d)
            with patch.object(r,"command",return_value=(1,"")), patch.object(r,"profile") as profile:
                with self.assertRaisesRegex(r.Blocked,"Keychain"):
                    r.candidate_ok(app,self.old)
                profile.assert_not_called()

    def test_rejects_same_expiration(self):
        with tempfile.TemporaryDirectory() as d:
            app=pathlib.Path(d)
            with patch.object(r,"command",return_value=(0,"")), patch.object(r,"now",return_value=self.at), \
                 patch.object(r,"profile",return_value={**self.p,"ExpirationDate":self.old}):
                with self.assertRaisesRegex(r.Blocked,"later expiry"):
                    r.candidate_ok(app,self.old)

    def test_does_not_install_when_signing_blocks(self):
        with patch.object(r,"receipt",return_value={}), patch.object(r,"record"), \
             patch.object(r,"installed_expiry",return_value=self.old), patch.object(r,"check_phone"), \
             patch.object(r,"build",side_effect=r.Blocked("Signing blocked")), patch.object(r,"dev") as dev:
            with self.assertRaisesRegex(r.Blocked,"Signing blocked"): r.renew()
            dev.assert_not_called()

    def test_reports_only_after_confirmed_install(self):
        for response in ({}, {"installedApplications":[{"bundleID": r.BUNDLE}]}):
            with patch.object(r,"receipt",return_value={}), patch.object(r,"record") as record, \
                 patch.object(r,"installed_expiry",return_value=self.old), patch.object(r,"check_phone") as phone, \
                 patch.object(r,"now",return_value=self.at), patch.object(r,"build",return_value=(self.app,self.new)), \
                 patch.object(r,"dev",return_value=response) as dev:
                if response:
                    self.assertIn("refreshed over Wi-Fi",r.renew())
                    self.assertEqual(record.call_args.args[0]["expiry"], self.new.isoformat())
                    self.assertEqual(phone.call_count,3)
                else:
                    with self.assertRaisesRegex(r.Blocked,"not verified"): r.renew()
                    self.assertEqual(record.call_count,1)
                dev.assert_called_once_with(["device","install","app"],self.app,timeout=105)

if __name__ == "__main__":
    unittest.main()
