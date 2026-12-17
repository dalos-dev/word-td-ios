#!/bin/sh
# Identity-check coverage: which code does `tools/golden.sh check` actually execute?
#   tools/coverage.sh            build an instrumented binary, run the identity check through it, print the summary
#   tools/coverage.sh report     reprint the summary from the last run (build/cov/export.json)
#   tools/coverage.sh detail     as report, plus every never-executed named function and every missed region
# The instrumented build is -Onone (about 10 s to build; the check then takes far longer than the optimised one).
# It must itself print IDENTICAL: that also shows the observable output does not depend on the optimisation level.
set -e
cd "$(dirname "$0")/.."
H=${SWIFT_HOST:-/home/claude/ios/tc/linux/host}
if [ "$1" != report ] && [ "$1" != detail ]; then
  rm -rf build/cov; mkdir -p build/cov
  "$H/bin/swiftc" -Onone -profile-generate -profile-coverage-mapping Core/*.swift Linux/*.swift Linux/equiv/*.swift -o build/core_cov 2>/dev/null
  BIN=build/core_cov COV_DIR="$PWD/build/cov" tools/golden.sh check
  "$H/bin/llvm-profdata" merge -o build/cov/golden.profdata build/cov/*.profraw
  "$H/bin/llvm-cov" export build/core_cov -instr-profile=build/cov/golden.profdata > build/cov/export.json 2>/dev/null
fi
# The same, restricted to the commands whose whole output is hashed: everything but the unit checks, which print
# three lines. (Since Q0 the fuzz counts as hashed: `fuzz N frames` folds every frame, haptic cue and save into a hash.)
# tools/golden.sh names each command's profile; unit-tests.profraw is the one left out.
if [ ! -f build/cov/export-hashed.json ]; then
  [ -f build/cov/unit-tests.profraw ] && [ -f build/cov/fuzz.profraw ] || { echo "expected one named profile per command of tools/golden.sh in build/cov"; exit 1; }
  "$H/bin/llvm-profdata" merge -o build/cov/hashed.profdata $(ls build/cov/*.profraw | grep -v '/unit-tests.profraw$')
  "$H/bin/llvm-cov" export build/core_cov -instr-profile=build/cov/hashed.profdata > build/cov/export-hashed.json 2>/dev/null
fi
python3 tools/cov_summary.py build/cov/export.json "$H/bin/swift-demangle" build/cov/export-hashed.json "$1"
