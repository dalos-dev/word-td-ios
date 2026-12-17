#!/bin/sh
# Code-quality metrics, one line per metric:  name value  # which direction is better; what it measures
#   tools/metrics.sh               all metrics (about 20 s: two type-checks, then tools/metrics.py)
#   tools/metrics.sh > before.txt; ...change...; tools/metrics.sh > after.txt; diff before.txt after.txt
#   tools/metrics.py --list NAME   the file:line items behind a metric (see the top of tools/metrics.py)
# Deterministic: depends only on the source text and the compiler version. Identity-check coverage is a separate,
# slower measurement: tools/coverage.sh (about 10 minutes), which prints lines of the same shape.
set -e
cd "$(dirname "$0")/.."
H=${SWIFT_HOST:-/home/claude/ios/tc/linux/host}
TC=${TC:-/home/claude/ios/tc/linux/iphone}; SDK=${SDK:-/home/claude/ios/sdk/iPhoneOS16.5.sdk}
# Compiler warnings from our own sources. -typecheck reports the same warnings as the -O build (compared on the
# baseline: the same 5), without the linker's "protected function" noise, in 6 s instead of 40.
W=$(mktemp); trap 'rm -f "$W"' EXIT
"$H/bin/swiftc" -typecheck Core/*.swift Linux/*.swift Linux/equiv/*.swift 2> "$W" || { echo "compiler-errors-linux-target 1"; cat "$W"; exit 1; }
printf '%-34s %-8s # %s\n' compiler-warnings-linux-target "$(grep -c ' warning: ' "$W" || true)" "lower is better; swiftc -typecheck Core/*.swift Linux/*.swift Linux/equiv/*.swift"
"$TC/bin/swiftc" -typecheck -target arm64-apple-ios15.0 -sdk "$SDK" -resource-dir "$TC/lib/swift" -module-name Archipelingo Core/*.swift iOS/main.swift 2> "$W" || { echo "compiler-errors-phone-target 1"; cat "$W"; exit 1; }
printf '%-34s %-8s # %s\n' compiler-warnings-phone-target "$(grep -c ' warning: ' "$W" || true)" "lower is better; swiftc -typecheck Core/*.swift iOS/main.swift for arm64-apple-ios15.0"
python3 tools/metrics.py
