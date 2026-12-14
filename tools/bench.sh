#!/bin/sh
# Benchmark: one line per case with its instruction count (callgrind Ir, repeatable) and minimum wall time.
#   tools/bench.sh                         every case, against build/core_test
#   BIN=path tools/bench.sh                against any built binary, so old and new can be run back to back
#   CASES="frame_day night_tick" tools/bench.sh     only some cases
#   RUNS=5      native runs per case; the wall time printed is the minimum over them (and over in-process repeats)
#   IR_RUNS=1   callgrind runs per case; with 2 or more the line also shows max-min of the counts (0 = repeatable)
#   KEEP=dir    keep callgrind.out.<case> there, for callgrind_annotate
#   NO_IR=1     wall time only (fast)
# The counts are of the measured region only (Linux/bench.swift: benchRegion); setup is outside it.
# Columns: case  Ir  Ir_spread  units  Ir/unit  wall_ms(min)
set -e
cd "$(dirname "$0")/.."
BIN=${BIN:-build/core_test}
RUNS=${RUNS:-5}
IR_RUNS=${IR_RUNS:-1}
# the same fixed hash seed the identity check uses, so dictionary order (and so the work) is the same every run
export SWIFT_DETERMINISTIC_HASHING=1
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
[ -n "$KEEP" ] && mkdir -p "$KEEP"
CASES=${CASES:-$("$BIN" bench list)}
printf '%-22s %14s %6s %9s %12s %10s\n' case Ir spread units Ir/unit wall_ms
for c in $CASES; do
  wall=""; units=""
  i=0
  while [ $i -lt "$RUNS" ]; do
    line=$("$BIN" bench "$c" | grep '^BENCH ')
    w=${line##*wall_ns=}; u=${line#*units=}; units=${u%% *}
    if [ -z "$wall" ] || [ "$w" -lt "$wall" ]; then wall=$w; fi
    i=$((i + 1))
  done
  ir="-"; spread="-"; per="-"
  if [ -z "$NO_IR" ]; then
    lo=""; hi=""
    i=0
    while [ $i -lt "$IR_RUNS" ]; do
      BENCH_REPS=1 valgrind --tool=callgrind --toggle-collect='*benchRegion*' --callgrind-out-file="$TMP/cg.$c" "$BIN" bench "$c" > "$TMP/out" 2> "$TMP/err" || { echo "$c: callgrind run failed"; tail -3 "$TMP/err"; exit 1; }
      v=$(awk '/^(summary|totals):/ { print $2; exit }' "$TMP/cg.$c")
      if [ -z "$lo" ] || [ "$v" -lt "$lo" ]; then lo=$v; fi
      if [ -z "$hi" ] || [ "$v" -gt "$hi" ]; then hi=$v; fi
      i=$((i + 1))
    done
    ir=$lo; spread=$((hi - lo))
    per=$(awk -v a="$ir" -v b="$units" 'BEGIN { if (b > 0) printf "%.1f", a / b; else print "-" }')
    [ -n "$KEEP" ] && cp "$TMP/cg.$c" "$KEEP/callgrind.out.$c"
  fi
  printf '%-22s %14s %6s %9s %12s %10s\n' "$c" "$ir" "$spread" "$units" "$per" "$(awk -v w="$wall" 'BEGIN { printf "%.3f", w / 1000000 }')"
done
