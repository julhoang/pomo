import contextlib
import io
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "Scripts"))
import performance as perf


class Reports(unittest.TestCase):
    def setUp(self):
        self.logs = io.StringIO()
        output = contextlib.redirect_stdout(self.logs)
        output.__enter__()
        self.addCleanup(output.__exit__, None, None, None)

    def test_size_thresholds(self):
        for key in ("app_bytes", "dmg_bytes"):
            for value, failed in [(90, False), (109, False), (110, False), (125, True)]:
                lines, result = perf.compare({key: value}, {key: 100})
                self.assertEqual(result, failed)
                self.assertEqual("⚠️" in lines[-1], 110 <= value < 125)

    def test_runtime_noise_and_zero(self):
        lines, failed = perf.compare({"idle_cpu_pct": 0.03, "peak_mib": 50, "launch_ms": 120},
                                     {"idle_cpu_pct": 0, "peak_mib": 40, "launch_ms": 100})
        self.assertFalse(failed)
        self.assertEqual(sum("⚠️" in line for line in lines), 2)

    def test_package_pair(self):
        images = [{"tag": tag} for tag in ["v3", "v2", "v1"]]
        self.assertEqual(perf.package_pair(images, "v2"), images[1:])
        self.assertIsNone(perf.package_pair(images, "v1"))
        self.assertIsNone(perf.package_pair(images, "v4"))
        self.assertIsNone(perf.package_pair(images + [images[-1]], "v2"))

    def test_quick_sample_is_not_a_full_baseline(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(perf, "ROOT", Path(tmp)):
            perf.record("benchmark", {"launch_ms": 100}, "full", samples=3)
            perf.record("benchmark", {"launch_ms": 50}, "quick", samples=1)
            perf.record("benchmark", {"launch_ms": 105}, "next", samples=3)
            report = (Path(tmp) / "benchmark/summary.md").read_text()
            self.assertIn("Baseline: full", report)
            self.assertNotIn("⚠️", report)

    def test_history_and_first_run(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(perf, "ROOT", Path(tmp)):
            self.assertFalse(perf.record("ci", {"app_bytes": 100}, "abc"))
            self.assertTrue(perf.record("ci", {"app_bytes": 125}, "def"))
            self.assertIn("Baseline: abc", (Path(tmp) / "ci/summary.md").read_text())
            self.assertEqual(len(perf.read(Path(tmp) / "ci/history.json", [])), 2)


if __name__ == "__main__":
    unittest.main()
