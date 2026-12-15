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


HISTORY = """## [1.0.0](https://github.com/julhoang/pomo/releases/tag/v1.0.0)

### ✨ New features

- Previous release.
"""
EMPTY = release.UNRELEASED + "\n\n".join(release.CATEGORIES) + "\n\n" + HISTORY
PENDING = EMPTY.replace("### 🐛 Bug fixes", "### 🐛 Bug fixes\n\n- Fixed **pause**.\n  More detail.")


class ChangelogTests(unittest.TestCase):
    def test_rollover_preserves_history_and_resets_all_categories(self):
        result = release.finalize_changelog(PENDING, TAG)
        self.assertTrue(result.startswith(EMPTY.removesuffix(HISTORY) + release.version_heading(TAG)))
        self.assertTrue(result.endswith(HISTORY))
        self.assertEqual(result.count("Fixed **pause**."), 1)
        notes = release.release_notes(result, TAG, False)
        self.assertTrue(notes.startswith("### 🐛 Bug fixes\n\n- Fixed **pause**.\n  More detail."))
        for excluded in ("Previous release", "New features", "Improvements", "Unreleased"):
            self.assertNotIn(excluded, notes)
        self.assertIn("First launch", notes)
        signed = release.release_notes(result, TAG, True)
        self.assertNotIn("First launch", signed)
        self.assertIn("Pomo.dmg.sha256", signed)

    def test_reject_empty_duplicate_and_malformed_entries(self):
        for text in (EMPTY, PENDING.replace("Bug fixes", "Other"), PENDING.replace("- Fixed", "Fixed")):
            with self.assertRaises(ValueError):
                release.finalize_changelog(text, TAG)
        with self.assertRaises(ValueError):
            release.finalize_changelog(PENDING, "v1.0.0")

    def test_prepare_requires_latest_version_and_no_pending_changes(self):
        for text, tag in ((EMPTY, TAG), (PENDING, "v1.0.0")):
            with self.assertRaises(ValueError):
                release.release_notes(text, tag, False)

    def test_repository_changelog_format(self):
        release.split_changelog((Path(__file__).resolve().parents[1] / "CHANGELOG.md").read_text())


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
            changelog = Path(tmp) / "CHANGELOG.md"
            changelog.write_text(release.finalize_changelog(PENDING, TAG))
            with patch.object(release, "CHANGELOG", changelog):
                release.prepare(TAG, SHA, folder, False)
                notes = folder / "release-notes.md"
                self.assertIn("Fixed **pause**", notes.read_text())
                notes.write_text("Edited notes")
                output.side_effect = ["", ""]
                release.prepare(TAG, SHA, folder, False)
                self.assertEqual(notes.read_text(), "Edited notes")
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
            self.assertEqual(command[-len(release.FILES):], [str(folder / f) for f in release.FILES])


if __name__ == "__main__":
    unittest.main()
