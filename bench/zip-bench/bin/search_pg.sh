#!/usr/bin/env bash
# search_pg.sh <fragment>  — substring, case-insensitive, over donor_name (zipbench-pg on 127.0.0.1:54329)
set -euo pipefail
q=${1:?fragment}
qs=${q//\'/\'\'}
export PGPASSWORD=${PGPASSWORD:-zipbench}
psql -h 127.0.0.1 -p 54329 -U postgres -d zipbench -v ON_ERROR_STOP=1 \
  -c '\timing on' \
  -c "SELECT count(*) AS matches FROM rcpt WHERE donor_name ILIKE '%${qs}%';" \
  -c "SELECT donor_name, city, employer, rcpt_date, amount, filing_id FROM rcpt WHERE donor_name ILIKE '%${qs}%' LIMIT 50;"
