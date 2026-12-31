#!/usr/bin/env bash
# load_duckdb.sh <dbwebexport.zip> [out.duckdb]
# One command: zip -> RCPT_CD.TSV -> 12 search columns -> DuckDB table `rcpt`.
# Prints rows read / loaded / rejected and seconds per step. Never drops a row silently.
set -euo pipefail
W="$(cd "$(dirname "$0")/.." && pwd)"
ZIP=${1:?path to dbwebexport.zip}; OUT=${2:-$W/data/rcpt.duckdb}
MEMBER='CalAccess/DATA/RCPT_CD.TSV'
EXPECTED_COLS=63
mkdir -p "$W/data" "$W/results"
FIXED="$W/data/fixed.tsv"; PARQ="$W/data/narrow.parquet"; REJ="$W/results/rejects.tsv"
now(){ date +%s.%N; }
el(){ awk -v a="$1" -v b="$2" 'BEGIN{printf "%.1f", b-a}'; }
T0=$(now)

# 1+3a. unzip only the member, strip the CRLF's CR, escape bare CR inside fields as literal \r
#       (DuckDB's CSV reader cannot parse a bare CR inside a field in strict mode).
t=$(now); unzip -p "$ZIP" "$MEMBER" | sed 's/\r$//; s/\r/\\r/g' > "$FIXED"; s_extract=$(el $t $(now))
t=$(now); lines=$(wc -l < "$FIXED"); s_count=$(el $t $(now)); rows_read=$((lines - 1))

# 3b. parse, keep 12 columns, every bad line goes to reject_errors (line, column, reason; never the raw text)
t=$(now)
duckdb -no-agent -c "SET VARIABLE src='$FIXED';" -f "$W/sql/duckdb_parse.sql" > "$W/results/parse_counts.txt"
s_parse=$(el $t $(now))
loaded=$(duckdb -no-agent -csv -c "SELECT count(*) FROM '$PARQ'" | tail -1)
rejected=$(( $(wc -l < "$REJ") > 0 ? $(tail -n +2 "$REJ" | cut -f1 | sort -u | wc -l) : 0 ))

# 4. write the table (dates parsed as M/D/YYYY h:mm:ss AM; amounts as DECIMAL(14,2); TRY casts, failures counted)
t=$(now); rm -f "$OUT"; duckdb -no-agent "$OUT" -f "$W/sql/duckdb_load.sql" > "$W/results/load_counts.txt"; s_table=$(el $t $(now))
in_table=$(duckdb -no-agent -csv -readonly "$OUT" -c "SELECT count(*) FROM rcpt" | tail -1)

total=$(el $T0 $(now))
echo "rows read:     $rows_read"
echo "rows loaded:   $loaded  (in table: $in_table)"
echo "rows rejected: $rejected  (details: $REJ)"
if [ $((loaded + rejected)) -ne "$rows_read" ] || [ "$in_table" != "$loaded" ]; then
  echo "ROW COUNT MISMATCH: read $rows_read != loaded $loaded + rejected $rejected (table $in_table)" >&2; exit 2
fi
printf 'step\tseconds\n1+3a unzip|escape CR\t%s\n2 count lines\t%s\n3b parse->parquet\t%s\n4 parquet->table\t%s\nTOTAL\t%s\n' \
  "$s_extract" "$s_count" "$s_parse" "$s_table" "$total"
echo "search: $W/bin/search_duckdb.sh 'part of a name'  ($OUT)"
