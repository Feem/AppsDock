#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
work="$(mktemp -d "${TMPDIR:-/tmp}/AppsDockTest.XXXXXX")"
trap 'rm -rf -- "$work"' EXIT
swift=(xcrun swiftc -module-cache-path "${TMPDIR:-/tmp}/AppsDockModuleCache" -target "$(uname -m)-apple-macosx14.0" -warnings-as-errors)
for test in Collection GroupBuilder; do
    "${swift[@]}" "Sources/$test.swift" "Tests/${test}Tests.swift" -o "$work/$test"
    "$work/$test"
done
"${swift[@]}" Sources/AppsDockIcon.swift Tests/IconTests.swift -o "$work/IconTests"
"$work/IconTests"
if [[ "${1:-}" == "--panel" ]]; then
    shift
    "${swift[@]}" -D PANEL_TEST Sources/*.swift Tests/PanelTests.swift -o "$work/PanelTests"
    "$work/PanelTests" "$@"
fi
