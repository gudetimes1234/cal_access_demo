-- Rows for the test suite (contributor_ids, prompt 25 A3), keyed to the test
-- fixture's own contributions so the committee page test can see them on
-- page 1 (10 gifts, newest first): gift 10 is "Stand Up Riverside Inc"
-- (an organization) and gift 9 is Gregory Brittain, both in filing 2827541/1.
-- One ID that resolves to fixture filer 1457476, one that resolves to nothing
-- (a federal FEC number). Every other fixture gift has no row: blank stays blank.
INSERT INTO contributor_ids (contribution_id, cmte_id, filer_id) VALUES (10, '1457476', '1457476');
INSERT INTO contributor_ids (contribution_id, cmte_id, filer_id) VALUES (9, 'C00401224', NULL);
