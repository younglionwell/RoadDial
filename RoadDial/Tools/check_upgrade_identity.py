"""Check two final signed iPhone .app bundles before an in-place upgrade."""
import plistlib
import subprocess
import sys
from pathlib import Path


def identity(bundle):
    info = plistlib.loads((bundle / "Info.plist").read_bytes())
    if info.get("DTPlatformName") != "iphoneos":
        raise ValueError("A signed iPhoneOS app is required")
    # Reject unsigned and ad-hoc lookalikes even if they copy the old entitlements.
    subprocess.run(["codesign", "--verify", "--strict", "-R", "=anchor apple generic", str(bundle)],
                   check=True, capture_output=True)
    output = subprocess.check_output(["codesign", "-d", "--entitlements", "-", "--xml", str(bundle)], stderr=subprocess.DEVNULL)
    ent = plistlib.loads(output)
    bundle_id = info["CFBundleIdentifier"]
    app_id = ent["application-identifier"]
    team = ent["com.apple.developer.team-identifier"]
    if not team or not app_id.endswith("." + bundle_id) or "*" in app_id:
        raise ValueError("Incomplete signing identity")
    groups = ent.get("keychain-access-groups", [app_id])
    if not isinstance(groups, list) or not groups or any(not isinstance(g, str) or not g for g in groups):
        raise ValueError("Invalid Keychain access groups")
    return bundle_id, team, app_id, groups


def main():
    if len(sys.argv) != 3:
        sys.exit("Usage: python3 Tools/check_upgrade_identity.py PREVIOUS_SIGNED.app NEW_SIGNED.app")
    try:
        before, after = [identity(Path(p)) for p in sys.argv[1:]]
    except (KeyError, ValueError, OSError, subprocess.CalledProcessError, plistlib.InvalidFileException):
        sys.exit("Upgrade blocked: both signed iPhone app identities must be verifiable.")
    for label, old, new in zip(("Bundle ID", "Team ID", "App ID prefix / application identifier", "Keychain access groups"), before, after):
        if old != new:
            sys.exit(f"Upgrade blocked: {label} changed.")
    print("PASS: bundle and signing identities and Keychain access groups match.")


if __name__ == "__main__":
    main()
