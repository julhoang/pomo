"""Measure Pomo builds and render comparable local and GitHub reports."""
import argparse
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import platform
import select
import statistics
import subprocess
import time

APP = Path("dist/Pomo.app")
ROOT = Path("dist/performance")
# Display name, unit, warning percentage, minimum absolute increase.
METRICS = {
    "app_bytes": ("App", "bytes", 10, 0),
    "dmg_bytes": ("DMG", "bytes", 10, 0),
    "build_s": ("Build", "s", None, 0),
    "launch_ms": ("Startup to ready", "ms", 20, 10),
    "peak_mib": ("Peak RSS", "MiB", 15, 1),
    "expiry_ms": ("Expiry error", "ms", None, 0),
}
for phase in ("idle", "running", "paused"):
    METRICS[phase + "_cpu_pct"] = (phase.title() + " CPU", "%", 25, 0.1)
    METRICS[phase + "_wakeups_s"] = (phase.title() + " interrupt wakeups", "/s", None, 0)


def benchmark():
    start = time.monotonic()
    with subprocess.Popen([str(APP / "Contents/MacOS/Pomo"), "--benchmark"],
                          stdout=subprocess.PIPE, text=True) as process:
        try:
            if not select.select([process.stdout], [], [], 30)[0]:
                raise TimeoutError("Pomo startup exceeded 30 seconds")
            if process.stdout.readline().strip() != "POMO_READY":
                raise RuntimeError("Pomo did not signal readiness")
            launch = (time.monotonic() - start) * 1000
            output, _ = process.communicate(timeout=60)
            if process.returncode:
                raise RuntimeError("Pomo benchmark failed")
        except BaseException:
            process.kill()
            raise
    return dict(json.loads(output), launch_ms=launch)


def display(key, value):
    if value is None:
        return "—"
    if key.endswith("_bytes"):
        return f"{value:,} bytes"
    return f"{value:.3f} {METRICS[key][1]}"


def compare(current, previous):
    lines = ["| Metric | Baseline | Current | Change |", "|---|---:|---:|---:|"]
    failed = False
    for key, (label, _, threshold, floor) in METRICS.items():
        if key not in current:
            continue
        old, new = previous.get(key), current[key]
        delta = "—"
        if old is not None:
            growth = (new - old) * 100 / old if old else None
            delta = display(key, new - old) if growth is None else f"{growth:+.1f}%"
            if delta == "-0.0%":
                delta = "0.0%"
            error = key.endswith("_bytes") and growth is not None and growth >= 25
            warn = threshold and new - old >= floor and (growth is None or growth >= threshold)
            if error or warn:
                level = "error" if error else "warning"
                print(f"::{level}::{label} increased by {delta}")
                delta += " ❌" if error else " ⚠️"
                failed |= error
        lines.append(f"| {label} | {display(key, old)} | {display(key, new)} | {delta} |")
    return lines, failed


def read(path, default):
    return json.loads(path.read_text()) if path.is_file() else default


def save(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=2, sort_keys=True) + "\n")


def package_pair(packages, tag):
    """Only compare one DMG per release, never two variants of the same tag."""
    tags = list(dict.fromkeys(p["tag"] for p in packages))
    if tag not in tags or tags[-1] == tag:
        return None
    pair = []
    for version in tags[tags.index(tag):tags.index(tag) + 2]:
        images = [p for p in packages if p["tag"] == version]
        if len(images) != 1:
            return None
        pair.append(images[0])
    return pair


def record(kind, metrics, revision, samples=0, ci=False):
    directory = ROOT / kind
    history = read(directory / "history.json", [])
    host = f"{platform.machine()} macOS {platform.mac_ver()[0].split('.')[0]}"
    comparable = [x for x in reversed(history)
                  if x["host"] == host and x["samples"] == samples]
    previous = comparable[0] if comparable else None
    row = dict(host=host, revision=revision, samples=samples, metrics=metrics,
               timestamp=datetime.now(timezone.utc).isoformat())
    lines = [f"## Pomo · {kind} · {revision}", "", host]
    if samples:
        lines += [f"Samples: {samples} (median, panel hidden). CPU is a percentage of one core."]
    elif ci:
        lines += ["Runtime samples unavailable without a desktop session."]
    if previous:
        lines += ["Baseline: " + previous["revision"] + " · " + previous["timestamp"][:10]]
    else:
        lines += ["No matching baseline for this platform and sample count yet."]
    table, failed = compare(metrics, previous["metrics"] if previous else {})
    lines += [""] + table
    if ci:
        if comparable:
            lines += ["", "### Recent builds", "",
                      "| Revision | App | Startup | Peak RSS | Running CPU |",
                      "|---|---:|---:|---:|---:|"]
            for item in [row] + comparable[:5]:
                values = [display(key, item["metrics"].get(key)) for key in
                          ("app_bytes", "launch_ms", "peak_mib", "running_cpu_pct")]
                lines.append("| " + " | ".join([item["revision"]] + values) + " |")
        packages = read(ROOT / "packages.json", [])
        if packages:
            lines += ["", "### Published disk images", ""]
            for package in packages[:10]:
                lines.append(f"- {package['tag']} · {package['name']} · {package['size']:,} bytes")
            tag = os.getenv("GITHUB_REF_NAME") if os.getenv("GITHUB_EVENT_NAME") == "release" else None
            pair = package_pair(packages, tag)
            if pair:
                current, prior = pair
                lines += ["", f"Comparing {current['tag']} with {prior['tag']}", ""]
                table, package_failed = compare({"dmg_bytes": current["size"]},
                                                {"dmg_bytes": prior["size"]})
                lines += [""] + table
                failed |= package_failed
        else:
            lines += ["", "No published DMG found."]
    save(directory / "current.json", row)
    save(directory / "history.json", (history + [row])[-1000:])
    report = "\n".join(lines) + "\n"
    (directory / "summary.md").write_text(report)
    print(report)
    if ci and os.getenv("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as summary:
            summary.write(report)
    return failed


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("mode", choices=["release", "debug", "dmg", "benchmark", "ci"])
    parser.add_argument("--seconds", type=float)
    parser.add_argument("--image", type=Path)
    parser.add_argument("--tag")
    parser.add_argument("--samples", type=int, choices=range(1, 11), default=3)
    parser.add_argument("--headless", action="store_true")
    args = parser.parse_args()
    revision = args.tag or subprocess.run(["git", "rev-parse", "--short", "HEAD"],
        capture_output=True, text=True).stdout.strip() or "source archive"
    if args.mode == "ci" and os.getenv("GITHUB_EVENT_NAME") == "release":
        revision = os.environ["GITHUB_REF_NAME"] + " · " + revision
    metrics = {}
    count = 0
    kind = args.mode
    if kind == "dmg":
        metrics["dmg_bytes"] = args.image.stat().st_size
        kind = "preview" if "preview" in args.image.name else "notarized"
    elif kind == "ci":
        build = read(ROOT / "release/current.json", None)
        if not build:
            parser.error("Run Scripts/build-app.sh --no-install before the CI report")
        metrics.update(build["metrics"])
    else:
        metrics["app_bytes"] = sum(p.stat().st_size for p in APP.rglob("*") if p.is_file())
    if args.seconds is not None:
        metrics["build_s"] = args.seconds
    if kind in ("benchmark", "ci") and not args.headless:
        count = args.samples
        runs = [benchmark() for _ in range(count)]
        metrics.update({k: statistics.median(r[k] for r in runs) for k in runs[0]})
    failed = record(kind, metrics, revision, count, kind == "ci")
    if failed and kind == "ci":
        raise SystemExit(1)


if __name__ == "__main__":
    main()
