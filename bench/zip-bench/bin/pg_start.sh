#!/usr/bin/env bash
# pg_start.sh [extra postgres -c flags...]  — throwaway PG18 on 127.0.0.1:54329, data in zip-bench/pg
set -euo pipefail
W="$(cd "$(dirname "$0")/.." && pwd)"
docker rm -f zipbench-pg >/dev/null 2>&1 || true
docker run -d --name zipbench-pg -p 127.0.0.1:54329:5432 \
  -e POSTGRES_PASSWORD=zipbench -e POSTGRES_DB=zipbench \
  -v "$W/pg:/var/lib/postgresql" -v "$W/data:/data:ro" \
  postgres:18 postgres "$@" >/dev/null
for i in $(seq 1 60); do docker exec zipbench-pg pg_isready -U postgres -q 2>/dev/null && break; sleep 1; done
docker exec zipbench-pg pg_isready -U postgres
