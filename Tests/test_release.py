import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "Scripts"))
import release

SHA = "a" * 40
TAG = "v9.8.7"
MAIN = {"object": {"sha": SHA}}
GREEN = dict(head_sha=SHA, head_branch="main", event="push", status="completed",
             conclusion="success", html_url="https://example.com/run")


class ReleaseTests(unittest.TestCase):
    def test_only_successful_main_push_for_exact_sha(self):
        with patch.object(release, "api", side_effect=[MAIN, {"workflow_runs": [GREEN]}]):
            release.require_ci(SHA)
        for change in (dict(head_sha="old"), dict(head_branch="other"), dict(event="release"),
                       dict(status="in_progress"), dict(conclusion=None), dict(conclusion="failure"),
                       dict(conclusion="cancelled"), dict(conclusion="skipped")):
            runs = [dict(GREEN, **change), GREEN]
            with self.subTest(change=change), patch.object(release, "api", side_effect=[MAIN, {"workflow_runs": runs}]):
                with self.assertRaises(SystemExit):
                    release.require_ci(SHA)

    def test_missing_run_or_moved_main(self):
        with patch.object(release, "api", side_effect=[MAIN, {"workflow_runs": []}]):
            with self.assertRaises(SystemExit):
                release.require_ci(SHA)
        with patch.object(release, "api", return_value=MAIN):
            with self.assertRaises(SystemExit):
                release.require_ci("old")

    def test_failed_ci_blocks_both_commands_before_writes(self):
        for action in ("prepare", "publish"):
            with patch.object(sys, "argv", ["release.py", action]), patch.object(release, "output", return_value=SHA), \
                    patch.object(release, "api", side_effect=[MAIN, {"workflow_runs": []}]), \
                    patch.object(release.subprocess, "run") as run:
                with self.assertRaises(SystemExit):
                    release.main()
                run.assert_not_called()

    @patch.object(release.subprocess, "run")
    @patch.object(release, "output")
    @patch.object(release, "api")
    def test_prepared_images_and_tag_are_bound_to_tested_commit(self, api, output, run):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp) / TAG
            image = Path(tmp) / "Pomo-9.8.7-local-preview.dmg"
            image.write_bytes(b"verified build")
            output.side_effect = ["", ""]
            release.prepare(TAG, SHA, folder, False)
            (folder / "release-notes.md").write_text("Test notes")
            run.reset_mock()
            output.side_effect = None
            output.return_value = "other"
            with self.assertRaises(SystemExit):
                release.publish(TAG, SHA, folder)
            output.return_value = SHA
            for name in release.FILES:
                path = folder / name
                original = path.read_bytes()
                path.write_bytes(b"changed")
                with self.assertRaises(SystemExit):
                    release.publish(TAG, SHA, folder)
                path.write_bytes(original)
            run.assert_not_called()
            api.side_effect = [{"sha": SHA}, MAIN, {"workflow_runs": []}]
            with self.assertRaises(SystemExit):
                release.publish(TAG, SHA, folder)
            self.assertEqual(run.call_count, 1)
            self.assertEqual(run.call_args.args[0][:2], ["git", "push"])
            api.side_effect = [{"sha": SHA}, MAIN, {"workflow_runs": [GREEN]}]
            release.publish(TAG, SHA, folder)
            command = run.call_args.args[0]
            self.assertEqual(command[:4], ["gh", "release", "create", TAG])
            self.assertEqual(command[-3:], [str(folder / f) for f in release.FILES])


if __name__ == "__main__":
    unittest.main()
