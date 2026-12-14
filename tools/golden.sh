#!/bin/sh
# Identity check: everything the program can be observed to produce through its real code paths, hashed.
#   tools/golden.sh record   write golden/manifest.sha256 from the current build
#   tools/golden.sh check    exit 0 only if every hash matches the committed manifest
# Covers: every drawing command and every picture of three scripted games played through the real screens
# (logbook, help, play, drag and drop, nights, summary, Keeper, Archipelago), the saved game, the unit checks,
# night-by-night traces of the rules engine, a 20,000-touch fuzz run, and the landmark and erasure sheets.
set -e
cd "$(dirname "$0")/.."
BIN=${BIN:-build/core_test}
# Swift seeds its hash tables differently in every process; that reorders the keys of the saved game and of printed
# dictionaries (nothing else: verified by diffing two runs). A fixed seed makes those byte-identical too.
export SWIFT_DETERMINISTIC_HASHING=1
OUT=$(mktemp -d)
trap 'rm -rf "$OUT"' EXIT
strip_times() { sed -E 's/[0-9]+\.[0-9]+ ?s\b/Ts/g; s/[0-9]+\.[0-9]+ ms/T ms/g'; }
: > "$OUT/manifest"
for w in oak zephyr puffin; do
  "$BIN" ui "$OUT/ui-$w" "$w" | strip_times > "$OUT/ui-$w.stdout"
  ( cd "$OUT/ui-$w" && find . -type f | LC_ALL=C sort | xargs sha256sum | sha256sum | cut -d' ' -f1 ) | sed "s/^/ui-$w-files /" >> "$OUT/manifest"
  echo "ui-$w-count $(find "$OUT/ui-$w" -type f | wc -l)" >> "$OUT/manifest"
  echo "ui-$w-stdout $(sha256sum < "$OUT/ui-$w.stdout" | cut -d' ' -f1)" >> "$OUT/manifest"
done
echo "unit-tests $("$BIN" test | strip_times | sha256sum | cut -d' ' -f1)" >> "$OUT/manifest"
for w in oak salt feather cobweb; do echo "trace-$w $("$BIN" trace "$w" | sha256sum | cut -d' ' -f1)" >> "$OUT/manifest"; done
echo "fuzz-20000 $("$BIN" fuzz 20000 | strip_times | sha256sum | cut -d' ' -f1)" >> "$OUT/manifest"
"$BIN" art "$OUT/art.raw" > /dev/null; echo "landmark-sheet $(sha256sum < "$OUT/art.raw" | cut -d' ' -f1)" >> "$OUT/manifest"
"$BIN" erasures "$OUT/er.raw"; echo "erasure-sheet $(sha256sum < "$OUT/er.raw" | cut -d' ' -f1)" >> "$OUT/manifest"
case "$1" in
  record) cp "$OUT/manifest" golden/manifest.sha256; echo "recorded $(wc -l < golden/manifest.sha256) hashes" ;;
  check) if diff golden/manifest.sha256 "$OUT/manifest"; then echo "IDENTICAL: $(wc -l < golden/manifest.sha256) of $(wc -l < golden/manifest.sha256) hashes match"; else echo "DIFFERENT"; exit 1; fi ;;
  *) cat "$OUT/manifest" ;;
esac
