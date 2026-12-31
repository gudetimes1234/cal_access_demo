#!/usr/bin/env bash
# timer.sh <engine> <step> <variant> <rows-or-"-"> -- <cmd...>
# Runs cmd under a 600 s cap, appends to results/timings.tsv.
set -uo pipefail
W="$(cd "$(dirname "$0")/.." && pwd)"
T="$W/results/timings.tsv"
[ -f "$T" ] || printf 'engine\tstep\tvariant\tseconds\trows\trows_per_s\tstatus\n' > "$T"

engine=$1; step=$2; variant=$3; rows=$4; shift 4
[ "$1" = "--" ] && shift

t0=$(date +%s.%N)
timeout --signal=INT --kill-after=15 600 "$@"
rc=$?
t1=$(date +%s.%N)
secs=$(awk -v a="$t0" -v b="$t1" 'BEGIN{printf "%.2f", b-a}')
status=ok
if [ $rc -eq 124 ] || [ $rc -eq 137 ]; then status=TIMEOUT_600s; elif [ $rc -ne 0 ]; then status="exit_$rc"; fi
rps='-'
if [[ "$rows" =~ ^[0-9]+$ ]]; then rps=$(awk -v r="$rows" -v s="$secs" 'BEGIN{printf "%.0f", r/s}'); fi
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$engine" "$step" "$variant" "$secs" "$rows" "$rps" "$status" >> "$T"
echo "[$engine/$step/$variant] ${secs}s rows=$rows rows/s=$rps $status" >&2
exit $rc
