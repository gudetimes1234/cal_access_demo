#!/usr/bin/env bash
# 8-way parallel COPY of data/narrow.tsv (split by lines first; split time included)
set -euo pipefail
W="$(cd "$(dirname "$0")/.." && pwd)"; export PGPASSWORD=${PGPASSWORD:-zipbench}
P="psql -h 127.0.0.1 -p 54329 -U postgres -d zipbench -q -v ON_ERROR_STOP=1"
mkdir -p "$W/data/parts"; split -n l/8 -d "$W/data/narrow.tsv" "$W/data/parts/narrow."
for f in "$W"/data/parts/narrow.0*; do
  $P -Atc "COPY rcpt FROM '/data/parts/$(basename "$f")' (FORMAT csv, DELIMITER E'\t', QUOTE '\"', ESCAPE '\"', NULL '');" &
done; wait
$P -Atc "SELECT count(*) AS loaded FROM rcpt;"
