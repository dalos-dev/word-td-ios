#!/bin/sh
# Identity check: everything the program can be observed to produce through its real code paths, hashed.
#   tools/golden.sh record   write golden/manifest.sha256 from the current build
#   tools/golden.sh check    exit 0 only if every hash matches the committed manifest
# Covers: every drawing command and every picture of three scripted games played through the real screens
# (logbook, help, play, drag and drop, nights, summary, Keeper, Archipelago), the saved game, the unit checks,
# night-by-night traces of the rules engine, a 20,000-touch fuzz run, and the landmark and erasure sheets.
# Added by package Q0 (after the first 17 lines, which are unchanged): a hash of every frame, haptic cue and save of the
# fuzz run; two more scripted games (`tour`) that chart an island and visit the curio draft, modifiers, undo, swap,
# shuffle, the purchases, staying on, leaving and resuming, relaunching, and a second island with a free landmark;
# the island generator over every word (`stress`) and the balance report (`analyze`).
# With COV_DIR set, each command writes its coverage profile to $COV_DIR/<name>.profraw (used by tools/coverage.sh).
set -e
cd "$(dirname "$0")/.."
BIN=${BIN:-build/core_test}
# Swift seeds its hash tables differently in every process; that reorders the keys of the saved game and of printed
# dictionaries (nothing else: verified by diffing two runs). A fixed seed makes those byte-identical too.
export SWIFT_DETERMINISTIC_HASHING=1
OUT=$(mktemp -d)
trap 'rm -rf "$OUT"' EXIT
run() { n=$1; shift; if [ -n "$COV_DIR" ]; then LLVM_PROFILE_FILE="$COV_DIR/$n.profraw" "$BIN" "$@"; else "$BIN" "$@"; fi; }
strip_times() { sed -E 's/[0-9]+\.[0-9]+ ?s\b/Ts/g; s/[0-9]+\.[0-9]+ ms/T ms/g'; }
: > "$OUT/manifest"
for w in oak zephyr puffin; do
  run ui-$w ui "$OUT/ui-$w" "$w" | strip_times > "$OUT/ui-$w.stdout"
  ( cd "$OUT/ui-$w" && find . -type f | LC_ALL=C sort | xargs sha256sum | sha256sum | cut -d' ' -f1 ) | sed "s/^/ui-$w-files /" >> "$OUT/manifest"
  echo "ui-$w-count $(find "$OUT/ui-$w" -type f | wc -l)" >> "$OUT/manifest"
  echo "ui-$w-stdout $(sha256sum < "$OUT/ui-$w.stdout" | cut -d' ' -f1)" >> "$OUT/manifest"
done
echo "unit-tests $(run unit-tests test | strip_times | sha256sum | cut -d' ' -f1)" >> "$OUT/manifest"
for w in oak salt feather cobweb; do echo "trace-$w $(run trace-$w trace "$w" | sha256sum | cut -d' ' -f1)" >> "$OUT/manifest"; done
# one fuzz run gives two lines: what it always printed, and (with `frames`) the hash of everything it drew, buzzed and saved
run fuzz fuzz 20000 frames > "$OUT/fuzz.stdout"
echo "fuzz-20000 $(grep -v '^fuzz frames ' "$OUT/fuzz.stdout" | strip_times | sha256sum | cut -d' ' -f1)" >> "$OUT/manifest"
run art art "$OUT/art.raw" > /dev/null; echo "landmark-sheet $(sha256sum < "$OUT/art.raw" | cut -d' ' -f1)" >> "$OUT/manifest"
run erasures erasures "$OUT/er.raw"; echo "erasure-sheet $(sha256sum < "$OUT/er.raw" | cut -d' ' -f1)" >> "$OUT/manifest"
# ---- added by Q0 ----
[ "$(grep -c '^fuzz frames ' "$OUT/fuzz.stdout")" = 1 ] || { echo "the fuzz printed no frame hash"; exit 1; }
echo "fuzz-frames $(grep '^fuzz frames ' "$OUT/fuzz.stdout" | sha256sum | cut -d' ' -f1)" >> "$OUT/manifest"
for w in aces lantern; do
  run tour-$w tour "$OUT/tour-$w" "$w" > "$OUT/tour-$w.stdout"
  ( cd "$OUT/tour-$w" && find . -type f | LC_ALL=C sort | xargs sha256sum | sha256sum | cut -d' ' -f1 ) | sed "s/^/tour-$w-files /" >> "$OUT/manifest"
  echo "tour-$w-count $(find "$OUT/tour-$w" -type f | wc -l)" >> "$OUT/manifest"
  echo "tour-$w-stdout $(sha256sum < "$OUT/tour-$w.stdout" | cut -d' ' -f1)" >> "$OUT/manifest"
done
echo "stress $(run stress stress | strip_times | sha256sum | cut -d' ' -f1)" >> "$OUT/manifest"
echo "analyze $(run analyze analyze | strip_times | sha256sum | cut -d' ' -f1)" >> "$OUT/manifest"
head -17 "$OUT/manifest" > "$OUT/first17"
case "$1" in
  record) cp "$OUT/manifest" golden/manifest.sha256; echo "recorded $(wc -l < golden/manifest.sha256) hashes" ;;
  # check17: only the 17 lines that existed before Q0, against the first 17 lines of the committed manifest
  check17) if head -17 golden/manifest.sha256 | diff - "$OUT/first17"; then echo "IDENTICAL: the 17 original hashes match"; else echo "DIFFERENT"; exit 1; fi ;;
  check) if diff golden/manifest.sha256 "$OUT/manifest"; then echo "IDENTICAL: $(wc -l < golden/manifest.sha256) of $(wc -l < golden/manifest.sha256) hashes match"; else echo "DIFFERENT"; exit 1; fi ;;
  *) cat "$OUT/manifest" ;;
esac
