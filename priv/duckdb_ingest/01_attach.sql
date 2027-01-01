-- Attach the SQLite file being built as `sq`. 03_load_sqlite.sql does this
-- itself for the full build; this file is for section-only builds.
INSTALL sqlite;
LOAD sqlite;
ATTACH getvariable('sqlite_path') AS sq (TYPE sqlite);
