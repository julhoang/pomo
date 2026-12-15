#!/bin/bash
# With no arguments run every stage. CI selects stages to report failures separately.
set -euo pipefail
cd "$(dirname "$0")/.."

summary="All validation checks passed."

validate_stage() {
    echo "==> $1"
    case "$1" in
        release) python3 -B -m unittest discover -b -s Tests -p "test_*release.py" ;;
        reports) python3 -B Tests/test_performance.py ;;
        timer) Scripts/test.sh ;;
        upgrade) Scripts/test-upgrade.sh ;;
        strict) swift build --disable-sandbox --product Pomo -Xswiftc -strict-concurrency=complete -Xswiftc -warnings-as-errors ;;
        build) Scripts/build-app.sh --no-install ;;
        smoke)
            if [[ "$(stat -f %Su /dev/console)" == "$(whoami)" ]]; then
                dist/Pomo.app/Contents/MacOS/Pomo --smoke
            else
                summary="Validation passed with native smoke checks skipped."
                echo "SKIP: Native smoke checks need an active Mac desktop for this user."
            fi
            ;;
        *) echo "Usage: $0 [release|reports|timer|upgrade|strict|build|smoke]" >&2; exit 2 ;;
    esac
}

case $# in
    0)
        for stage in release reports timer upgrade strict build smoke; do
            validate_stage "$stage"
        done
        echo "$summary"
        ;;
    1) validate_stage "$1" ;;
    *) echo "Expected at most one stage." >&2; exit 2 ;;
esac
