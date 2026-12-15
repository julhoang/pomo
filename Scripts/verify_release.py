"""Read-only checks for Pomo's public release, downloads and release workflow."""
import hashlib
from html.parser import HTMLParser
import json
from pathlib import Path
import plistlib
import re
import subprocess
import tempfile
import time

REPO = "julhoang/pomo"
STANDARD_IMAGE = "Pomo.dmg"
WEBSITE_IMAGE = "Pomo-app.dmg"
LEGACY_WEBSITE_IMAGE = "Pomo-Website.dmg"
# Keep the current website live through the first release with the new filename.
IMAGES = (STANDARD_IMAGE, WEBSITE_IMAGE, LEGACY_WEBSITE_IMAGE)
CHECKSUM_IMAGES = (STANDARD_IMAGE, WEBSITE_IMAGE)
FILES = (*IMAGES, *(name + ".sha256" for name in CHECKSUM_IMAGES))
LEGACY_FILES = (STANDARD_IMAGE, LEGACY_WEBSITE_IMAGE, STANDARD_IMAGE + ".sha256")

BASE = f"https://github.com/{REPO}/releases"
LATEST = f"https://api.github.com/repos/{REPO}/releases/latest"
WEBSITE = "https://pomo.juliahoang.com/"
TAG = r"v[0-9]+\.[0-9]+\.[0-9]+"
ERRORS = (OSError, subprocess.CalledProcessError, ValueError, KeyError, TypeError, plistlib.InvalidFileException)


def release_files(data):
    names = {asset["name"] for asset in data["assets"]}
    if WEBSITE_IMAGE not in names and WEBSITE_IMAGE + ".sha256" not in names:
        return LEGACY_FILES
    required = (STANDARD_IMAGE, WEBSITE_IMAGE, *(name + ".sha256" for name in CHECKSUM_IMAGES))
    return FILES if LEGACY_WEBSITE_IMAGE in names else required

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def api(path):
    return json.loads(subprocess.check_output(["gh", "api", f"repos/{REPO}/{path}"]))


def fetch(url, *options):
    return subprocess.check_output(["curl", "-q", "-fsSL", "--proto", "=https", "--max-time", "30",
                                    "--retry", "2", "--retry-all-errors", "--user-agent", "Pomo", *options, url])


def require(condition, message):
    if not condition:
        raise ValueError(message)


def latest_release(expected=None, attempts=1):
    for attempt in range(attempts):
        try:
            data = json.loads(fetch(LATEST))
            tag = data["tag_name"]
            require(re.fullmatch(TAG, tag) and not data["draft"] and not data["prerelease"],
                    "Expected a stable public release")
            require(not expected or tag == expected, f"Latest is {tag}, expected {expected}")
            return data
        except ERRORS:
            if attempt + 1 == attempts:
                raise
            time.sleep(5)


class DownloadLink(HTMLParser):
    def __init__(self):
        super().__init__()
        self.links = []

    def handle_starttag(self, tag, attrs):
        attributes = dict(attrs)
        if tag == "a" and "download" in (attributes.get("class") or "").split():
            self.links.append(attributes.get("href"))


def website(data):
    page = DownloadLink()
    page.feed(fetch(WEBSITE).decode())
    valid_links = {f"{BASE}/latest/download/{asset['name']}" for asset in data["assets"]
                   if asset["name"] in (WEBSITE_IMAGE, LEGACY_WEBSITE_IMAGE) and asset["state"] == "uploaded"}
    require(len(page.links) == 1 and page.links[0] in valid_links, "Unexpected website download button")


def check_updates(data, folder):
    # Compile the local production parser. Never run code from a downloaded app.
    probe = folder / "update-check"
    subprocess.run(["swiftc", "Sources/TimerCore/PomoRelease.swift", "Scripts/VerifyUpdate.swift",
                    "-o", str(probe)], check=True)
    previous = max((item for item in api("releases?per_page=100")
                    if not item["draft"] and not item["prerelease"] and
                    item["published_at"] < data["published_at"] and re.fullmatch(TAG, item["tag_name"])),
                   key=lambda item: item["published_at"], default=None)
    installed = previous["tag_name"][1:] if previous else "0.0.0"
    url = subprocess.check_output([str(probe), installed], input=json.dumps(data).encode()).decode().strip()
    require(url == f"{BASE}/download/{data['tag_name']}/Pomo.dmg", "Unexpected in-app update URL")
    fetch(url, "--head", "--output", "/dev/null")


def download(data, folder, archived=False, expected_files=None):
    assets = {asset["name"]: asset for asset in data["assets"]}
    for name in expected_files or release_files(data):
        asset = assets[name]
        require(asset["state"] == "uploaded", f"{name} is not uploaded")
        route = f"download/{data['tag_name']}" if archived else "latest/download"
        fetch(f"{BASE}/{route}/{name}", "--output", str(folder / name))
        require((folder / name).stat().st_size == asset["size"], f"Wrong download size for {name}")


def check_digests(data, folder, expected):
    hashes = {name: digest(folder / name) for name in release_files(data)}
    for asset in data["assets"]:
        name = asset["name"]
        if name in hashes and asset.get("digest"):
            require(asset["digest"] == "sha256:" + hashes[name], f"GitHub digest mismatch for {name}")
    checksum = hashes["Pomo.dmg"]
    require(not expected or checksum == expected, "Downloaded DMG differs from the prepared image")
    for name in IMAGES:
        if name in hashes:
            require(hashes[name] == checksum, f"{name} differs from the standard image")
    for name in CHECKSUM_IMAGES:
        checksum_file = name + ".sha256"
        if checksum_file in hashes:
            require((folder / checksum_file).read_text().strip() == f"{checksum}  {name}",
                    f"Invalid {checksum_file}")


def inspect_image(folder, tag):
    image = folder / "Pomo.dmg"
    mount = folder / "mount"
    mount.mkdir()
    subprocess.run(["hdiutil", "verify", "-quiet", image], check=True)
    subprocess.run(["hdiutil", "attach", "-quiet", "-readonly", "-nobrowse", "-mountpoint", mount, image], check=True)
    try:
        app = mount / "Pomo.app"
        subprocess.run(["codesign", "--verify", "--strict", "--all-architectures", app], check=True)
        info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
        require(info["CFBundleIdentifier"] == "io.github.julhoang.pomo" and
                info["CFBundleShortVersionString"] == tag[1:], "Unexpected app identifier or version")
        subprocess.run(["lipo", app / "Contents/MacOS/Pomo", "-verify_arch", "arm64", "x86_64"], check=True)
    finally:
        subprocess.run(["hdiutil", "detach", "-quiet", mount], check=True)


def release_ci(tag, expected_sha=None, timeout=900):
    sha = api(f"commits/{tag}")["sha"]
    require(not expected_sha or sha == expected_sha, "Published tag changed commits")
    deadline = time.monotonic() + timeout
    path = f"actions/workflows/ci.yml/runs?event=release&head_sha={sha}&per_page=100"
    while True:
        run = next((item for item in api(path)["workflow_runs"]
                    if item["event"] == "release" and item["head_sha"] == sha and item["head_branch"] == tag), None)
        if run and run["status"] == "completed":
            require(run["conclusion"] == "success", f"{run['conclusion']} {run['html_url']}")
            return
        require(time.monotonic() < deadline, f"No completed release CI for {tag} before timeout")
        print(f"Waiting for {tag} release CI…", flush=True)
        time.sleep(15)


def verify(tag=None, sha=None, checksum=None, archived=False):
    failures = []

    def check(label, action):
        try:
            action()
        except ERRORS as error:
            failures.append(label)
            print(f"FAIL {label} — {error}", flush=True)
            return False
        print(f"PASS {label}", flush=True)
        return True

    try:
        if archived:
            data = json.loads(fetch(f"https://api.github.com/repos/{REPO}/releases/tags/{tag}"))
            require(data["tag_name"] == tag and not data["draft"] and not data["prerelease"],
                    f"Expected public stable release {tag}")
        else:
            data = latest_release(tag, attempts=7 if sha else 1)
    except ERRORS as error:
        raise SystemExit(f"FAIL Public release — {error}") from error
    tag = data["tag_name"]
    print(f"PASS Public {'archived' if archived else 'Latest'} release {tag}", flush=True)
    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp)
        if archived:
            print("SKIP Website and update discovery follow Latest.")
        else:
            check("Website download button", lambda: website(data))
            check("In-app update discovery", lambda: check_updates(data, folder))
        if check("Public downloads", lambda: download(data, folder, archived, FILES if sha else None)) and check(
                "SHA-256 and matching images", lambda: check_digests(data, folder, checksum)):
            check("App version, signature and both architectures", lambda: inspect_image(folder, tag))
        else:
            print("SKIP Disk image inspection requires verified downloads.")
    check("Release CI", lambda: release_ci(tag, sha))
    if failures:
        raise SystemExit(f"{tag} verification failed: {', '.join(failures)}")
    print(f"All post-release checks passed for {tag}.")
