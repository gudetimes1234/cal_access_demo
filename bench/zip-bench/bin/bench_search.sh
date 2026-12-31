#!/usr/bin/env bash
# bench_search.sh <engine: duckdb|pg> [variant]  — 3 fragments x 3 runs, appends results/searches.tsv
set -uo pipefail
W="$(cd "$(dirname "$0")/.." && pwd)"
engine=$1; variant=${2:-baseline}
S="$W/results/searches.tsv"
[ -f "$S" ] || printf 'engine\tvariant\tquery\trun\tmatches\tcount_s\tselect_s\n' > "$S"
for q in ilia spielberg smith; do
  for r in 1 2 3; do
    out=$("$W/bin/search_${engine}.sh" "$q" 2>&1)
    if [ "$engine" = duckdb ]; then
      m=$(echo "$out" | grep -A3 'matches' | grep -E '^│ +[0-9]+ +│' | sed -E 's/[^0-9]//g')
      times=$(echo "$out" | grep -oE 'real [0-9.]+' | awk '{print $2}')
    else
      m=$(echo "$out" | grep -A2 '^ *matches' | grep -E '^ +[0-9]+$' | sed -E 's/[^0-9]//g')
      times=$(echo "$out" | grep -oE 'Time: [0-9.]+ ms' | awk '{printf "%.3f\n", $2/1000}')
    fi
    c=$(echo "$times" | sed -n 1p); s=$(echo "$times" | sed -n 2p)
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$engine" "$variant" "$q" "$r" "$m" "$c" "$s" | tee -a "$S"
  done
done
