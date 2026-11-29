#!/usr/bin/python3
import argparse, datetime as dt, fcntl, json, os, pathlib, plistlib, re, signal, subprocess, sys, tempfile, time
from contextlib import contextmanager

HOME = pathlib.Path.home()
DATA = HOME / "Library/Application Support/RoadDial Renewal"
CONFIG = DATA / "config.json"
REPO = BASE = None
CACHE = HOME / "Library/Developer/Xcode/UserData/Provisioning Profiles"
LABEL = "com.roaddial.local.renewal"
AGENT = HOME / "Library/LaunchAgents" / (LABEL + ".plist")
BUNDLE = "com.roaddial.local.dashboard"
TEAM = "TESTTEAM00"
DEVICE = "test-device"
COMMIT = ""
VERSION = "1.5"
BUILD = "6"
PERIOD = dt.timedelta(hours=24)
BACKOFF = dt.timedelta(hours=6)
UTC = dt.timezone.utc

class Blocked(Exception):
    pass

def configure():
    global REPO, BASE, TEAM, DEVICE, COMMIT, VERSION, BUILD
    if not CONFIG.is_file():
        raise Blocked("Create the local configuration file first. See the RenewalHelper README.")
    try:
        cfg = json.loads(CONFIG.read_text())
        REPO = pathlib.Path(cfg["project_directory"]).expanduser().resolve(strict=True)
        BASE = pathlib.Path(cfg["baseline_signed_app"]).expanduser().resolve(strict=True)
        TEAM, DEVICE, COMMIT = [cfg[k] for k in ("team_id", "device_id", "source_commit")]
        if not all(isinstance(v, str) for v in (TEAM, DEVICE, COMMIT)):
            raise ValueError()
        if not (re.fullmatch(r"[A-Z0-9]{10}", TEAM) and re.fullmatch(r"[A-Za-z0-9-]{20,40}", DEVICE)
                and re.fullmatch(r"[a-f0-9]{40}", COMMIT) and (REPO / "RoadDial.xcodeproj").is_dir()
                and BASE.suffix == ".app"):
            raise ValueError()
        info = plistlib.loads((BASE / "Info.plist").read_bytes())
        if info["CFBundleIdentifier"] != BUNDLE:
            raise ValueError()
        VERSION, BUILD = info["CFBundleShortVersionString"], info["CFBundleVersion"]
        if not matches(profile(BASE / "embedded.mobileprovision")):
            raise ValueError()
    except (TypeError, ValueError, OSError, KeyError, subprocess.SubprocessError):
        raise Blocked("Invalid local configuration or baseline profile. See the RenewalHelper README.")

def now():
    return dt.datetime.now(UTC)

def parse(s):
    return dt.datetime.fromisoformat(s).astimezone(UTC)

def local(t):
    return t.astimezone().strftime("%Y-%m-%d %H:%M %Z")

def command(args, timeout=20, strict=True):
    proc = subprocess.Popen([str(a) for a in args], stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, start_new_session=True, text=True,
                            env={**os.environ, "PATH":"/usr/bin:/bin:/usr/sbin:/sbin"})
    try:
        output, _ = proc.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        try: os.killpg(proc.pid, signal.SIGKILL)
        except ProcessLookupError: pass
        output, _ = proc.communicate()
        return 124, output
    if strict and proc.returncode:
        raise Blocked("A required macOS command failed. No further action was taken.")
    return proc.returncode, output

def profile(file):
    result = subprocess.run(["/usr/bin/openssl", "cms", "-verify", "-inform", "DER",
                             "-in", str(file), "-noverify"], stdout=subprocess.PIPE,
                            stderr=subprocess.DEVNULL, timeout=10, check=True)
    return plistlib.loads(result.stdout)

def expiry(p):
    return p["ExpirationDate"].replace(tzinfo=UTC)

def matches(p):
    return (p.get("TeamIdentifier") == [TEAM]
        and p.get("Entitlements", {}).get("application-identifier") == TEAM + "." + BUNDLE
        and DEVICE in p.get("ProvisionedDevices", [])
        and p.get("LocalProvision") is True
        and p.get("Entitlements", {}).get("get-task-allow") is True)

def receipt():
    p = DATA / "receipt.json"
    if not p.exists():
        return {}
    data = json.loads(p.read_text())
    if data.get("bundle") != BUNDLE or data.get("team") != TEAM or data.get("device") != DEVICE:
        raise Blocked("The local installation record does not match this RoadDial setup.")
    return data

def record(data):
    new = DATA / "receipt.tmp"
    new.write_text(json.dumps({"bundle": BUNDLE, "team": TEAM, "device": DEVICE, **data})+"\n")
    new.replace(DATA / "receipt.json")

def installed_expiry(rec):
    if rec.get("expiry"):
        return parse(rec["expiry"])
    return expiry(profile(BASE / "embedded.mobileprovision"))

def mode_status(due):
    return "Renewal due." if due - now() <= PERIOD else "Not due yet."

def dev(action, *args, timeout=25):
    with tempfile.TemporaryDirectory(dir=DATA) as d:
        output = pathlib.Path(d) / "response.json"
        rc, msg = command(["/usr/bin/xcrun", "devicectl", *action, "--device", DEVICE,
                            "--timeout", str(timeout), "--json-output", output, *args],
                           timeout=timeout+8, strict=False)
        if rc or not output.is_file():
            raise Blocked("Cannot complete the requested connection to your iPhone. Unlock it and check the local network.")
        data = json.loads(output.read_text())
        if data.get("info", {}).get("outcome") != "success":
            raise Blocked("The iPhone did not confirm the requested operation.")
        return data["result"]

def check_phone():
    details = dev(["device", "info", "details"])
    if details.get("connectionProperties", {}).get("transportType") != "localNetwork":
        raise Blocked("The iPhone is not connected through Xcode over the local network.")
    result = dev(["device", "info", "apps"], "--bundle-id", BUNDLE)
    apps = result.get("apps", [])
    hit = [a for a in apps if a.get("bundleIdentifier") == BUNDLE]
    if len(hit) != 1 or hit[0].get("version") != VERSION or str(hit[0].get("bundleVersion")) != str(BUILD):
        raise Blocked(f"The paired iPhone does not have the configured RoadDial {VERSION} ({BUILD}). No install was attempted.")
    return hit[0]

def candidate_ok(app, prior):
    if not app.exists():
        raise Blocked("Xcode did not produce a signed iPhone app.")
    rc, _ = command(["/usr/bin/python3", REPO / "Tools/check_upgrade_identity.py", BASE, app], strict=False)
    if rc:
        raise Blocked("Refused install: the app identity or Keychain access groups do not match.")
    p = profile(app / "embedded.mobileprovision")
    if not matches(p):
        raise Blocked("Refused install: the profile does not match RoadDial and the paired iPhone.")
    new = expiry(p)
    if new <= prior or new <= now() + PERIOD:
        raise Blocked("Apple did not issue a profile with a sufficiently later expiry. Kept the current app.")
    rc, check = command(["/usr/bin/codesign", "-d", "--extract-certificates=" + str(app.parent / "verified-signing-"), app], strict=False)
    leaf = app.parent / "verified-signing-0"
    try:
        if rc or not leaf.is_file() or leaf.read_bytes() not in p.get("DeveloperCertificates", []):
            raise Blocked("Refused install: the embedded profile does not include the signing certificate.")
    finally:
        for item in app.parent.glob("verified-signing-*"):
            item.unlink(missing_ok=True)
    return new

@contextmanager
def hide_cached(run):
    backup = run / "previous-cache"
    backup.mkdir()
    try:
        for path in sorted(CACHE.glob("*.mobileprovision")):
            try:
                is_ours = matches(profile(path))
            except (ValueError,OSError,subprocess.SubprocessError):
                continue
            if is_ours:
                path.replace(backup / path.name)
        yield
    finally:
        for item in sorted(backup.glob("*.mobileprovision")):
            dest = CACHE / item.name
            if not dest.exists():
                item.replace(dest)

def build(prior, log):
    rc, head = command(["/usr/bin/git", "-C", REPO, "rev-parse", "HEAD"])
    rc, status = command(["/usr/bin/git", "-C", REPO, "status", "--porcelain", "--untracked-files=all"])
    if head.strip() != COMMIT or status.strip():
        raise Blocked("RoadDial's pinned source changed. The helper won't deploy a different build.")
    builddir = DATA / "Build"
    app = builddir / "Build/Products/Release-iphoneos/RoadDial.app"
    x = ["/usr/bin/xcodebuild", "-project", REPO / "RoadDial.xcodeproj", "-scheme", "RoadDial",
         "-configuration", "Release", "-destination", "generic/platform=iOS", "-derivedDataPath", builddir,
         "DEVELOPMENT_TEAM=" + TEAM]
    r, out = command([*x, "build"], timeout=180, strict=False)
    log.write_text(out)
    if r == 124:
        raise Blocked("Signing timed out. Unlock the Mac and allow the Apple Development key if macOS asks.")
    if r == 0:
        try:
            return app, candidate_ok(app, prior)
        except Blocked as e:
            if "sufficiently later" not in str(e):
                raise
    with tempfile.TemporaryDirectory(dir=CACHE) as workspace:
        with hide_cached(pathlib.Path(workspace)):
            r, out = command([*x, "-allowProvisioningUpdates", "build"], timeout=180, strict=False)
            with log.open("a") as f: f.write(out)
            if r != 0 and r != 124:
                # Xcode sometimes writes a new profile after reporting a first-pass account error.
                r, out = command([*x, "build"], timeout=180, strict=False)
                with log.open("a") as f: f.write(out)
            if r == 124:
                raise Blocked("Signing timed out. Unlock the Mac and allow the Apple Development key if macOS asks.")
            if r:
                raise Blocked("Xcode could not renew or sign. Check Xcode Settings → Accounts or the Mac’s Keychain prompt.")
            return app, candidate_ok(app, prior)

def renew(automatic=False):
    rec = receipt()
    old = installed_expiry(rec)
    if automatic:
        if old - now() > PERIOD:
            return "Not due. Last known expiry: " + local(old)
        retry = rec.get("attempt")
        if retry and now() < parse(retry) + BACKOFF:
            return "Waiting before retry. Last known expiry: " + local(old)
    check_phone()
    # Confirm the installed copy and current connection again after building.
    rec.update(expiry=old.isoformat(), attempt=now().isoformat())
    record(rec)
    app, new = build(old, DATA / "build.log")
    check_phone()
    result = dev(["device", "install", "app"], app, timeout=105)
    if not any(a.get("bundleID", a.get("bundleIdentifier")) == BUNDLE for a in result.get("installedApplications", [])):
        raise Blocked("Install outcome was not verified. Inspect RoadDial before attempting another refresh.")
    check_phone()
    record({"expiry": new.isoformat(), "updated": now().isoformat()})
    return "RoadDial refreshed over Wi-Fi. New expiry: " + local(new)

def auto_enable():
    AGENT.parent.mkdir(exist_ok=True)
    uid = os.getuid()
    domain = "gui/" + str(uid)
    if AGENT.exists():
        raise Blocked("Auto-renewal is already configured. Disable it first if you need to re-enable it.")
    with AGENT.open("xb") as f:
        plistlib.dump({"Label":LABEL, "ProgramArguments":["/usr/bin/python3", str(pathlib.Path(__file__).resolve()), "auto"],
                      "RunAtLoad":True, "StartInterval":3600, "LimitLoadToSessionType":"Aqua", "ProcessType":"Background",
                      "StandardOutPath":str(DATA / "agent.log"), "StandardErrorPath":str(DATA / "agent.log")}, f)
    rc, _ = command(["/bin/launchctl", "bootstrap", domain, AGENT], strict=False)
    if rc:
        AGENT.unlink(missing_ok=True)
        raise Blocked("macOS did not enable the background job.")
    return "Auto-renewal enabled. The Mac checks at login and hourly while you’re logged in."

def auto_disable():
    uid = os.getuid()
    if AGENT.exists():
        domain = "gui/" + str(uid) + "/" + LABEL
        rc, _ = command(["/bin/launchctl", "bootout", domain], strict=False)
        alive, _ = command(["/bin/launchctl", "print", domain], strict=False)
        if alive == 0:
            raise Blocked("macOS did not stop the background job.")
        AGENT.unlink()
    return "Auto-renewal disabled."

def main():
    os.umask(0o077)
    DATA.mkdir(parents=True, exist_ok=True)
    p = argparse.ArgumentParser()
    p.add_argument("action", choices=["status","check","refresh","auto","enable","disable"])
    a = p.parse_args().action
    try:
        if a != "disable":
            configure()
        if a == "status":
            r = receipt()
            age = installed_expiry(r)
            enabled = AGENT.exists()
            s = "Last known expiry: " + local(age) + "\n" + mode_status(age)
            s += "\nAuto-renewal: " + ("configured" if enabled else "off")
            if (DATA / "outcome.txt").exists():
                s += "\nLast operation: " + (DATA / "outcome.txt").read_text().strip()
            print(s)
            return 0
        with (DATA / "lock").open("a") as lock:
            limit = time.monotonic() + (10 if a == "auto" else 0)
            while True:
                try:
                    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                    break
                except BlockingIOError:
                    if time.monotonic() >= limit:
                        raise Blocked("A renewal check is already running.")
                    time.sleep(0.2)
            if a == "check":
                check_phone()
                message = f"RoadDial {VERSION} ({BUILD}) is reachable over the local network. Nothing was installed."
            elif a == "enable":
                message = auto_enable()
            elif a == "disable":
                message = auto_disable()
            else:
                message = renew(a == "auto")
        if a != "auto" or not message.startswith(("Not due", "Waiting before retry")):
            (DATA / "outcome.txt").write_text(message + "\n")
        print(message)
        return 0
    except (Blocked, OSError, ValueError, KeyError, subprocess.SubprocessError) as e:
        msg = str(e) if isinstance(e, Blocked) else "A local file or signing check failed. No further action was taken."
        if a != "status":
            (DATA / "outcome.txt").write_text(msg + "\n")
        print(msg)
        return 1

if __name__ == "__main__":
    sys.exit(main())
