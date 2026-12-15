#!/usr/bin/env python3
"""Prepare local Pomo release assets and publish them only after main CI passes."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import sys

REPO = "julhoang/pomo"
FILES = ("Pomo.dmg", "Pomo-Website.dmg", "Pomo.dmg.sha256")


def output(*args):
    return subprocess.check_output(args, text=True).strip()


def api(path):
    return json.loads(output("gh", "api", f"repos/{REPO}/{path}"))


def require_ci(sha):
    if api("git/ref/heads/main")["object"]["sha"] != sha:
        raise SystemExit("Release commit must match the current GitHub main branch.")
    runs = api(f"actions/workflows/ci.yml/runs?branch=main&event=push&head_sha={sha}&per_page=1")["workflow_runs"]
    if not runs:
        raise SystemExit(f"No main push CI run found for {sha}.")
    run = runs[0]
    if (run["head_sha"], run["head_branch"], run["event"], run["status"], run["conclusion"]) != (
        sha, "main", "push", "completed", "success"
    ):
        raise SystemExit(f"CI has not passed for {sha}. See {run['html_url']}")
    print(f"CI passed for {sha} ({run['html_url']})", flush=True)


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def prepare(tag, sha, folder, notarize):
    ref = f"refs/tags/{tag}"
    if output("git", "ls-remote", "--tags", f"https://github.com/{REPO}.git", ref):
        raise SystemExit("Remote tag already exists. Choose a new version.")
    if output("git", "tag", "--list", tag):
        if output("git", "rev-parse", ref + "^{commit}") != sha:
            raise SystemExit("Local tag points to another commit. Choose a new version.")
    else:
        subprocess.run(["git", "tag", "-a", tag, sha, "-m", f"Pomo {tag[1:]}"], check=True)
    options = [] if notarize else ["--preview"]
    subprocess.run(["Scripts/build-dmg.sh", *options, tag], check=True)
    image = folder.parent / ("Pomo.dmg" if notarize else f"Pomo-{tag[1:]}-local-preview.dmg")
    folder.mkdir(parents=True, exist_ok=True)
    for name in FILES[:2]:
        shutil.copyfile(image, folder / name)
    checksum = digest(image)
    (folder / FILES[2]).write_text(f"{checksum}  Pomo.dmg\n")
    (folder / "build.json").write_text(json.dumps({"commit": sha, "sha256": checksum}))
    print(f"Review {folder} and write release-notes.md there before publishing.")


def publish(tag, sha, folder):
    ref = f"refs/tags/{tag}"
    if output("git", "rev-parse", ref + "^{commit}") != sha:
        raise SystemExit("Local tag differs from the tested commit.")
    build = json.loads((folder / "build.json").read_text())
    checksum = build["sha256"]
    if build["commit"] != sha or any(digest(folder / name) != checksum for name in FILES[:2]):
        raise SystemExit("Prepared images differ from the tested build.")
    if (folder / FILES[2]).read_text() != f"{checksum}  Pomo.dmg\n":
        raise SystemExit("Incorrect checksum file.")
    notes = folder / "release-notes.md"
    if not notes.read_text().strip():
        raise SystemExit("Missing release notes.")
    subprocess.run(["git", "push", f"https://github.com/{REPO}.git", ref], check=True)
    if api(f"commits/{tag}")["sha"] != sha:
        raise SystemExit("Remote tag differs from the tested commit.")
    require_ci(sha)
    subprocess.run(["gh", "release", "create", tag, "--repo", REPO, "--verify-tag",
                    "--title", f"Pomo {tag[1:]}", "--notes-file", str(notes), "--latest",
                    *(str(folder / name) for name in FILES)], check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["check", "prepare", "publish"])
    parser.add_argument("--notarize", action="store_true", help="Sign and notarize during preparation")
    args = parser.parse_args()
    if args.notarize and args.action != "prepare":
        parser.error("--notarize only applies to prepare")
    os.chdir(Path(__file__).resolve().parents[1])
    sha = output("git", "rev-parse", "HEAD")
    require_ci(sha)
    if args.action == "check":
        return
    if output("git", "status", "--porcelain"):
        raise SystemExit("Commit or set aside local edits before releasing.")
    version = plistlib.loads(Path("Resources/Info.plist").read_bytes())["CFBundleShortVersionString"]
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
        raise SystemExit("Expected a three-part app version.")
    tag = "v" + version
    folder = Path("dist") / tag
    if args.action == "prepare":
        prepare(tag, sha, folder, args.notarize)
    else:
        publish(tag, sha, folder)


if __name__ == "__main__":
    try:
        main()
    except (OSError, subprocess.CalledProcessError, ValueError, KeyError) as error:
        sys.exit(f"Release stopped. {error}")
