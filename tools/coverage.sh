#!/bin/sh
# Identity-check coverage: which code does `tools/golden.sh check` actually execute?
#   tools/coverage.sh            build an instrumented binary, run the identity check through it, print the summary
#   tools/coverage.sh report     reprint the summary from the last run (build/cov/export.json)
#   tools/coverage.sh detail     as report, plus every never-executed named function and every missed region
# The instrumented build is -Onone (about 10 s to build, about 10 minutes to run the check on this 2-core box).
# It must itself print IDENTICAL: that also shows the observable output does not depend on the optimisation level.
set -e
cd "$(dirname "$0")/.."
H=${SWIFT_HOST:-/home/claude/ios/tc/linux/host}
if [ "$1" != report ] && [ "$1" != detail ]; then
  rm -rf build/cov; mkdir -p build/cov
  "$H/bin/swiftc" -Onone -profile-generate -profile-coverage-mapping Core/*.swift Linux/*.swift -o build/core_cov 2>/dev/null
  BIN=build/core_cov LLVM_PROFILE_FILE="$PWD/build/cov/g-%p.profraw" tools/golden.sh check
  "$H/bin/llvm-profdata" merge -o build/cov/golden.profdata build/cov/*.profraw
  "$H/bin/llvm-cov" export build/core_cov -instr-profile=build/cov/golden.profdata > build/cov/export.json 2>/dev/null
fi
# The same, restricted to the commands whose whole output is hashed (ui x3, trace x4, art, erasures): the unit checks
# print three lines and the fuzz prints one, so code that only they reach is executed but barely observed.
# golden.sh starts 11 processes in a fixed order; the profiles are told apart by that order (oldest first).
if [ ! -f build/cov/export-hashed.json ]; then
  set -- $(ls -tr build/cov/g-*.profraw) "$1"
  [ $# -eq 12 ] || { echo "expected 11 profiles, one per command in tools/golden.sh"; exit 1; }
  "$H/bin/llvm-profdata" merge -o build/cov/hashed.profdata "$1" "$2" "$3" "$5" "$6" "$7" "$8" "${10}" "${11}"
  "$H/bin/llvm-cov" export build/core_cov -instr-profile=build/cov/hashed.profdata > build/cov/export-hashed.json 2>/dev/null
  shift 11
fi
python3 tools/cov_summary.py build/cov/export.json "$H/bin/swift-demangle" build/cov/export-hashed.json "$1"
