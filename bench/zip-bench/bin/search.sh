#!/usr/bin/env bash
# search_duckdb.sh <fragment> [db]  — substring, case-insensitive, over donor_name
set -euo pipefail
W="$(cd "$(dirname "$0")/.." && pwd)"
q=${1:?fragment}; db=${2:-$W/data/rcpt.duckdb}
# escape single quotes for a SQL literal
qs=${q//\'/\'\'}
duckdb -no-agent -readonly "$db" -c ".timer on" \
  -c "SELECT count(*) AS matches FROM rcpt WHERE donor_name ILIKE '%${qs}%';" \
  -c "SELECT donor_name, city, employer, rcpt_date, amount, filing_id FROM rcpt WHERE donor_name ILIKE '%${qs}%' LIMIT 50;"
