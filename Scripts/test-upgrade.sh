#!/bin/bash
# Run the production store in fresh processes without starting or installing Pomo.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p dist
work=$(mktemp -d "$PWD/dist/upgrade.XXXXXXXX")
trap 'rm -rf "$work"' EXIT

swiftc -emit-library -static -emit-module -module-name TimerCore \
    -emit-module-path "$work/TimerCore.swiftmodule" Sources/TimerCore/*.swift -o "$work/libTimerCore.a"
swiftc -I "$work" -L "$work" -lTimerCore -strict-concurrency=complete -warnings-as-errors \
    Sources/Pomo/{TimerStore,TimerPersistence,TimerScheduler,MainRunLoopTimer,AlarmPlayer,UpdateChecker}.swift \
    Tests/UpgradeChecks.swift -o "$work/upgrade-checks"
"$work/upgrade-checks"
