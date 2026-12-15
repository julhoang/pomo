#!/usr/bin/env python3
"""Prepare local Pomo release assets and publish them only after main CI passes."""
import argparse
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import sys

from verify_release import CHECKSUM_IMAGES, FILES, IMAGES, REPO, TAG, api, digest, verify

CHANGELOG = Path("CHANGELOG.md")
CATEGORIES = ("### ✨ New features", "### 🔧 Improvements", "### 🐛 Bug fixes")
UNRELEASED = "# Changelog\n\n## Unreleased\n\n"


def split_changelog(text):
    pending, separator, history = text.partition("\n## [")
    if not pending.startswith(UNRELEASED) or not separator or "\n## Unreleased" in history:
        raise ValueError("Expected Unreleased followed by versioned changelog entries.")
    sections = re.split(r"^(### .+)$", pending[len(UNRELEASED):], flags=re.MULTILINE)
    if sections[0].strip() or tuple(sections[1::2]) != CATEGORIES:
        raise ValueError("Keep the three Unreleased headings in their original order.")
    entries = []
    for heading, body in zip(CATEGORIES, sections[2::2]):
        if body.strip():
            if not body.strip().startswith("- "):
                raise ValueError(f"Expected a bullet under {heading}.")
            entries.append(f"{heading}\n\n{body.strip()}")
    return "\n\n".join(entries), "## [" + history


def version_heading(tag):
    return f"## [{tag[1:]}](https://github.com/{REPO}/releases/tag/{tag})"


def finalize_changelog(text, tag):
    entries, history = split_changelog(text)
    if not entries:
        raise ValueError("Add a user-facing change under Unreleased first.")
    if any(line.startswith(f"## [{tag[1:]}]") for line in history.splitlines()):
        raise ValueError(f"{tag} already appears in the changelog.")
    template = UNRELEASED + "\n\n".join(CATEGORIES)
    return f"{template}\n\n{version_heading(tag)}\n\n{entries}\n\n{history}"


def release_notes(text, tag, notarize):
    pending, history = split_changelog(text)
    latest = history.partition("\n## ")[0]
    heading, _, body = latest.partition("\n")
    if pending or heading != version_heading(tag) or not re.search(r"^- ", body, re.MULTILINE):
        raise ValueError(f"Finalize the changelog for {tag} before preparing the release.")
    notes = body.strip() + """

### Installation

Download **Pomo.dmg** for macOS 13 or later on Apple Silicon or Intel. Open the disk image and drag Pomo into Applications.

To verify the download, save `Pomo.dmg.sha256` alongside `Pomo.dmg` and run `shasum -a 256 -c Pomo.dmg.sha256` in that folder.
"""
    if not notarize:
        notes += """
### First launch

This build is ad hoc signed and has not been notarized by Apple. If macOS can’t verify the developer, follow [Apple’s guidance](https://support.apple.com/en-us/102445). Verify the download before choosing **System Settings → Privacy & Security → Open Anyway**. Stop if macOS reports malware or damage.
"""
    return notes


def output(*args):
    return subprocess.check_output(args, text=True).strip()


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


def prepare(tag, sha, folder, notarize):
    changelog = CHANGELOG.read_text()
    notes = release_notes(changelog, tag, notarize)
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
    for name in IMAGES:
        shutil.copyfile(image, folder / name)
    checksum = digest(image)
    for name in CHECKSUM_IMAGES:
        (folder / (name + ".sha256")).write_text(f"{checksum}  {name}\n")
    (folder / "build.json").write_text(json.dumps({"commit": sha, "sha256": checksum}))
    notes_path = folder / "release-notes.md"
    if not notes_path.exists() or notes_path.read_text() == release_notes(changelog, tag, not notarize):
        notes_path.write_text(notes)
    elif notes_path.read_text() != notes:
        print(f"Preserved edited {notes_path}. Review the changes and signing instructions.")
    print(f"Review {folder} including release-notes.md before publishing.")


def publish(tag, sha, folder):
    ref = f"refs/tags/{tag}"
    if output("git", "rev-parse", ref + "^{commit}") != sha:
        raise SystemExit("Local tag differs from the tested commit.")
    build = json.loads((folder / "build.json").read_text())
    checksum = build["sha256"]
    if build["commit"] != sha or any(digest(folder / name) != checksum for name in IMAGES):
        raise SystemExit("Prepared images differ from the tested build.")
    if any((folder / (name + ".sha256")).read_text() != f"{checksum}  {name}\n" for name in CHECKSUM_IMAGES):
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
    return checksum


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["changelog", "check", "prepare", "publish", "verify"])
    parser.add_argument("tag", nargs="?", help="Expected Latest tag for verify, e.g. v1.1.3")
    parser.add_argument("--archived", action="store_true", help="Verify a specific tag independently of Latest")
    parser.add_argument("--notarize", action="store_true", help="Sign and notarize during preparation")
    args = parser.parse_args()
    if args.notarize and args.action != "prepare":
        parser.error("--notarize only applies to prepare")
    os.chdir(Path(__file__).resolve().parents[1])
    if args.tag and (args.action != "verify" or not re.fullmatch(TAG, args.tag)):
        parser.error("Only verify accepts an optional vX.Y.Z tag")
    if args.archived and not args.tag:
        parser.error("--archived requires a release tag")
    if args.action == "verify":
        verify(args.tag, archived=args.archived)
        return
    version = plistlib.loads(Path("Resources/Info.plist").read_bytes())["CFBundleShortVersionString"]
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
        raise SystemExit("Expected a three-part app version.")
    tag = "v" + version
    if args.action == "changelog":
        CHANGELOG.write_text(finalize_changelog(CHANGELOG.read_text(), tag))
        print(f"Finalized {tag}. Review and commit CHANGELOG.md with Resources/Info.plist.")
        return
    sha = output("git", "rev-parse", "HEAD")
    require_ci(sha)
    if args.action == "check":
        return
    if output("git", "status", "--porcelain"):
        raise SystemExit("Commit or set aside local edits before releasing.")
    folder = Path("dist") / tag
    if args.action == "prepare":
        prepare(tag, sha, folder, args.notarize)
    else:
        checksum = publish(tag, sha, folder)
        print(f"Published {tag}. If verification fails, retry with python3 Scripts/release.py verify {tag}.", flush=True)
        verify(tag, sha, checksum)


if __name__ == "__main__":
    try:
        main()
    except (OSError, subprocess.CalledProcessError, ValueError, KeyError) as error:
        sys.exit(f"Release stopped. {error}")
