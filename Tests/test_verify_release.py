import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "Scripts"))
import release
import verify_release as checks

TAG = "v1.2.3"
SHA = "a" * 40
DATA = dict(tag_name=TAG, draft=False, prerelease=False, published_at="2026-01-01",
            assets=[dict(name=name, size=3, state="uploaded") for name in checks.FILES])
RUN = dict(event="release", head_sha=SHA, head_branch=TAG, status="completed",
           conclusion="success", html_url="https://example.com/run")


class VerificationTests(unittest.TestCase):
    def test_publish_checks_the_exact_build_after_success_only(self):
        with patch.object(sys, "argv", ["release.py", "publish"]), patch.object(release, "require_ci"), \
                patch.object(release, "output", side_effect=[SHA, "", SHA, ""]), \
                patch.object(release, "publish", side_effect=["hash", OSError()]) as publish, \
                patch.object(release, "verify") as verify:
            release.main()
            tag = publish.call_args.args[0]
            verify.assert_called_once_with(tag, SHA, "hash")
            with self.assertRaises(OSError):
                release.main()
            verify.assert_called_once()

    @patch.object(checks.time, "sleep")
    def test_latest_can_lag_but_must_be_stable(self, sleep):
        with patch.object(checks, "fetch", side_effect=[json.dumps(dict(DATA, tag_name="v1.2.2")), json.dumps(DATA)]):
            self.assertEqual(checks.latest_release(TAG, attempts=2), DATA)
            sleep.assert_called_once()
        for change in (dict(prerelease=True), dict(draft=True), dict(tag_name="v1.2.2")):
            with patch.object(checks, "fetch", return_value=json.dumps(dict(DATA, **change))):
                with self.assertRaises(ValueError):
                    checks.latest_release(TAG)

    def test_wrong_website_link(self):
        with patch.object(checks, "fetch", return_value=b'<a class="download" href="other">'):
            with self.assertRaises(ValueError):
                checks.website(DATA)

    def test_website_link_must_match_an_uploaded_website_asset(self):
        legacy = dict(DATA, assets=[asset for asset in DATA["assets"] if asset["name"] in checks.LEGACY_FILES])
        self.assertEqual(checks.release_files(legacy), checks.LEGACY_FILES)
        for name in (checks.WEBSITE_IMAGE, checks.LEGACY_WEBSITE_IMAGE):
            html = f'<a class="download" href="{checks.BASE}/latest/download/{name}">'.encode()
            with patch.object(checks, "fetch", return_value=html):
                checks.website(DATA)
                if name == checks.WEBSITE_IMAGE:
                    with self.assertRaises(ValueError):
                        checks.website(legacy)
                else:
                    checks.website(legacy)

    def test_wrong_update_link(self):
        with patch.object(checks, "api", return_value=[]), patch.object(subprocess, "run"), \
                patch.object(subprocess, "check_output", return_value=b"https://example.com/other"):
            with self.assertRaises(ValueError):
                checks.check_updates(DATA, Path("test"))

    def test_checksums_and_downloaded_bytes(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            for name in checks.IMAGES:
                (folder / name).write_bytes(b"dmg")
            checksum = checks.digest(folder / checks.STANDARD_IMAGE)
            for name in checks.CHECKSUM_IMAGES:
                (folder / (name + ".sha256")).write_text(f"{checksum}  {name}\n")
            checks.check_digests(DATA, folder, checksum)
            with self.assertRaises(ValueError):
                checks.check_digests(DATA, folder, "other")
            for path in (folder / name for name in checks.FILES):
                original = path.read_bytes()
                path.write_bytes(b"bad")
                with self.assertRaises(ValueError):
                    checks.check_digests(DATA, folder, None)
                path.write_bytes(original)

    def test_archive_uses_pinned_urls(self):
        with tempfile.TemporaryDirectory() as tmp:
            def get(url, option, destination):
                self.assertIn(f"/download/{TAG}/", url)
                Path(destination).write_bytes(b"dmg")
            with patch.object(checks, "fetch", side_effect=get):
                checks.download(DATA, Path(tmp), archived=True)

    def test_missing_asset_prevents_mount(self):
        with patch.object(checks, "fetch", return_value=json.dumps(dict(DATA, assets=[]))), \
                patch.object(checks, "inspect_image") as mount, patch.object(checks, "release_ci") as ci:
            with self.assertRaisesRegex(SystemExit, "Public downloads"):
                checks.verify(TAG, archived=True)
            mount.assert_not_called()
            ci.assert_called_once()

    @patch.object(checks.time, "sleep")
    def test_wait_for_matching_release_run(self, sleep):
        unrelated = [dict(RUN, event="push"), dict(RUN, head_sha="other"), dict(RUN, head_branch="other")]
        with patch.object(checks, "api", side_effect=[{"sha": SHA}, {"workflow_runs": unrelated},
                {"workflow_runs": [dict(RUN, status="queued")]}, {"workflow_runs": [RUN]}]):
            checks.release_ci(TAG, SHA)
            self.assertEqual(sleep.call_count, 2)

    def test_failed_ci_and_missing_ci(self):
        for runs in ([], [dict(RUN, conclusion="failure")], [dict(RUN, conclusion="cancelled")]):
            with patch.object(checks, "api", side_effect=[{"sha": SHA}, {"workflow_runs": runs}]):
                with self.assertRaises(ValueError):
                    checks.release_ci(TAG, SHA, timeout=0)


if __name__ == "__main__":
    unittest.main()
