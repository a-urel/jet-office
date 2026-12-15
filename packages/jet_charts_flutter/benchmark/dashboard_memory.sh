#!/usr/bin/env bash
# Measures the memory of the dashboard benchmark's page of 12 tiles (P3's;
# the J5 page of 14 is timed only) over an empty page, with each chart's own
# text measurer and with one shared measurer (decision 0029, point 7; docs/benchmark.md, "Dashboard").
#
# Each sample is one `flutter test` process, as a process's resident set size
# does not shrink back once it has grown; the variants take turns, five
# samples each, and the script prints each variant's median RSS growth and
# live painter count. Run it from packages/jet_charts_flutter.
set -euo pipefail
export LC_ALL=C

runs="${1:-5}"
variants=(jetchart own shared)
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT

for ((run = 1; run <= runs; run++)); do
  for variant in "${variants[@]}"; do
    flutter test benchmark/dashboard_benchmark_test.dart \
      --plain-name 'memory probe' \
      --dart-define=JET_DASHBOARD_VARIANT="$variant" 2>&1 |
      grep -o "RESULT $variant rss [0-9-]* painters [0-9-]*" >>"$out/$variant" ||
      { echo "run $run of $variant failed" >&2; exit 1; }
  done
done

for variant in "${variants[@]}"; do
  rss="$(awk '{print $4}' "$out/$variant" | sort -n | awk '{a[NR]=$1} END {print a[int((NR+1)/2)]}')"
  painters="$(awk '{print $6}' "$out/$variant" | sort -n | awk '{a[NR]=$1} END {print a[int((NR+1)/2)]}')"
  all="$(awk '{printf "%s ", $4}' "$out/$variant")"
  printf '%-9s median RSS growth %6.1f MiB, painters %s (samples: %s)\n' \
    "$variant" "$(echo "$rss / 1048576" | bc -l)" "$painters" "$all"
done
