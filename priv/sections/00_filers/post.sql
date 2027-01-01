CREATE INDEX filers_type_idx ON filers (filer_type, display_name);
CREATE VIRTUAL TABLE filers_fts USING fts5(display_name, content='filers', content_rowid='id', tokenize='trigram');
INSERT INTO filers_fts(filers_fts) VALUES ('rebuild');
