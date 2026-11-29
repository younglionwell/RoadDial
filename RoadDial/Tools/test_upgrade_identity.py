"""Exercise the upgrade gate with a genuine signed reference and disposable copies."""
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path


def check(old, new, expected):
    tool = Path(__file__).with_name("check_upgrade_identity.py")
    run = subprocess.run([sys.executable, tool, old, new], capture_output=True)
    if (run.returncode == 0) != expected:
        raise RuntimeError("Unexpected upgrade identity decision")


def main():
    if len(sys.argv) != 2:
        sys.exit("Usage: python3 Tools/test_upgrade_identity.py PREVIOUS_SIGNED.app")
    old = Path(sys.argv[1]).resolve()
    check(old, old, True)
    with tempfile.TemporaryDirectory() as tmp:
        bundle = Path(tmp) / old.name
        shutil.copytree(old, bundle, symlinks=True)
        entitlements = subprocess.check_output(["codesign", "-d", "--entitlements", "-", "--xml", str(old)],
                                             stderr=subprocess.DEVNULL)
        ent = Path(tmp) / "same.entitlements"
        ent.write_bytes(entitlements)
        subprocess.run(["codesign", "--remove-signature", str(bundle)], check=True, capture_output=True)
        check(old, bundle, False)
        subprocess.run(["codesign", "--force", "--sign", "-", "--entitlements", str(ent), str(bundle)],
                       check=True, capture_output=True)
        check(old, bundle, False)
    print("PASS: genuine signature accepted; unsigned and ad-hoc copies of the same app rejected.")


if __name__ == "__main__":
    main()
