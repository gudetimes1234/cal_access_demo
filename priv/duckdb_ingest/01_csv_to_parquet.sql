-- Convert RCPT_CD.TSV and CVR_CAMPAIGN_DISCLOSURE_CD.TSV to Parquet, ONCE.
-- Read only the columns the ingest needs (CVR's 9 phone/fax/email columns
-- are excluded here, at read time -- Decision 5 of the plan, columns.ex
-- cvr_privacy_columns/2 -- so they are never staged, not even transiently).
-- All columns are read as VARCHAR (no type inference); dates/amounts are
-- cast later, in classification, with counted TRY casts
-- (see rules.ex/classify.ex, calaccess_parse_date/calaccess_parse_amount).
-- Quote characters are literal text: quote='' disables CSV quoting
-- entirely, matching parser.ex's "split on literal tab, not CSV-aware".
--
-- Structural rejects (wrong field count -- e.g. the real RCPT_CD lines
-- 6754635/6754636 pair, split across two physical lines by a literal
-- line break inside CTRIB_NAML, or the CVR lines with 87-113 fields from
-- a literal tab inside a name field) are captured via DuckDB's CSV
-- store_rejects, then copied into our own rejects log WITHOUT the raw
-- line content (csv_line) -- raw lines can contain donor names, phone
-- numbers etc. and must never be stored or printed (the Never-rule).

SET memory_limit = '2GB';
SET threads = 2;

-- Variables rcpt_tsv, cvr_tsv, out_dir are set by the caller (the mix
-- task) via `SET VARIABLE name = '...';` statements run before this file.

-- ===================== RCPT_CD.TSV =====================

CREATE OR REPLACE TABLE rcpt_csv_rejects AS SELECT * FROM (SELECT 1) WHERE false;

-- A NUL byte (0x00) is valid UTF-8 but Postgres text columns can never
-- store one -- parser.ex rejects it per-line, before field splitting, for
-- exactly this reason. DuckDB's CSV reader doesn't reject on NUL bytes
-- (they don't violate column count), so it's filtered out here by hand,
-- checked across every column this pipeline actually keeps.
CREATE OR REPLACE MACRO rcpt_has_nul_byte(filing_id, amend_id, line_item, rec_type, form_type, tran_id, entity_cd,
    ctrib_naml, ctrib_namf, ctrib_namt, ctrib_nams, ctrib_city, ctrib_st, ctrib_zip4, ctrib_emp,
    ctrib_occ, ctrib_self, tran_type, rcpt_date, date_thru, amount, cum_ytd, cum_oth, ctrib_dscr,
    cmte_id, tres_naml, tres_namf, tres_namt, tres_nams, tres_city, tres_st, tres_zip4, intr_naml,
    intr_namf, intr_namt, intr_nams, intr_city, intr_st, intr_zip4, intr_emp, intr_occ, intr_self,
    cand_naml, cand_namf, cand_namt, cand_nams, office_cd, offic_dscr, juris_cd, juris_dscr, dist_no,
    off_s_h_cd, bal_name, bal_num, bal_juris, sup_opp_cd, memo_code, memo_refno, bakref_tid,
    xref_schnm, xref_match, int_rate, intr_cmteid) AS (
  position(chr(0) in concat_ws(chr(1), filing_id, amend_id, line_item, rec_type, form_type, tran_id,
    entity_cd, ctrib_naml, ctrib_namf, ctrib_namt, ctrib_nams, ctrib_city, ctrib_st, ctrib_zip4,
    ctrib_emp, ctrib_occ, ctrib_self, tran_type, rcpt_date, date_thru, amount, cum_ytd, cum_oth,
    ctrib_dscr, cmte_id, tres_naml, tres_namf, tres_namt, tres_nams, tres_city, tres_st, tres_zip4,
    intr_naml, intr_namf, intr_namt, intr_nams, intr_city, intr_st, intr_zip4, intr_emp, intr_occ,
    intr_self, cand_naml, cand_namf, cand_namt, cand_nams, office_cd, offic_dscr, juris_cd,
    juris_dscr, dist_no, off_s_h_cd, bal_name, bal_num, bal_juris, sup_opp_cd, memo_code,
    memo_refno, bakref_tid, xref_schnm, xref_match, int_rate, intr_cmteid)) > 0
);

COPY (
  SELECT
    filing_id, amend_id, line_item, rec_type, form_type, tran_id, entity_cd,
    ctrib_naml, ctrib_namf, ctrib_namt, ctrib_nams, ctrib_city, ctrib_st,
    ctrib_zip4, ctrib_emp, ctrib_occ, ctrib_self, tran_type, rcpt_date,
    date_thru, amount, cum_ytd, cum_oth, ctrib_dscr, cmte_id, tres_naml,
    tres_namf, tres_namt, tres_nams, tres_city, tres_st, tres_zip4, intr_naml,
    intr_namf, intr_namt, intr_nams, intr_city, intr_st, intr_zip4, intr_emp,
    intr_occ, intr_self, cand_naml, cand_namf, cand_namt, cand_nams, office_cd,
    offic_dscr, juris_cd, juris_dscr, dist_no, off_s_h_cd, bal_name, bal_num,
    bal_juris, sup_opp_cd, memo_code, memo_refno, bakref_tid, xref_schnm,
    xref_match, int_rate, intr_cmteid
  FROM read_csv(
    getvariable('rcpt_tsv'),
    delim = '\t', header = true, quote = '', escape = '', null_padding = false,
    columns = {
      'filing_id': 'VARCHAR', 'amend_id': 'VARCHAR', 'line_item': 'VARCHAR',
      'rec_type': 'VARCHAR', 'form_type': 'VARCHAR', 'tran_id': 'VARCHAR',
      'entity_cd': 'VARCHAR', 'ctrib_naml': 'VARCHAR', 'ctrib_namf': 'VARCHAR',
      'ctrib_namt': 'VARCHAR', 'ctrib_nams': 'VARCHAR', 'ctrib_city': 'VARCHAR',
      'ctrib_st': 'VARCHAR', 'ctrib_zip4': 'VARCHAR', 'ctrib_emp': 'VARCHAR',
      'ctrib_occ': 'VARCHAR', 'ctrib_self': 'VARCHAR', 'tran_type': 'VARCHAR',
      'rcpt_date': 'VARCHAR', 'date_thru': 'VARCHAR', 'amount': 'VARCHAR',
      'cum_ytd': 'VARCHAR', 'cum_oth': 'VARCHAR', 'ctrib_dscr': 'VARCHAR',
      'cmte_id': 'VARCHAR', 'tres_naml': 'VARCHAR', 'tres_namf': 'VARCHAR',
      'tres_namt': 'VARCHAR', 'tres_nams': 'VARCHAR', 'tres_city': 'VARCHAR',
      'tres_st': 'VARCHAR', 'tres_zip4': 'VARCHAR', 'intr_naml': 'VARCHAR',
      'intr_namf': 'VARCHAR', 'intr_namt': 'VARCHAR', 'intr_nams': 'VARCHAR',
      'intr_city': 'VARCHAR', 'intr_st': 'VARCHAR', 'intr_zip4': 'VARCHAR',
      'intr_emp': 'VARCHAR', 'intr_occ': 'VARCHAR', 'intr_self': 'VARCHAR',
      'cand_naml': 'VARCHAR', 'cand_namf': 'VARCHAR', 'cand_namt': 'VARCHAR',
      'cand_nams': 'VARCHAR', 'office_cd': 'VARCHAR', 'offic_dscr': 'VARCHAR',
      'juris_cd': 'VARCHAR', 'juris_dscr': 'VARCHAR', 'dist_no': 'VARCHAR',
      'off_s_h_cd': 'VARCHAR', 'bal_name': 'VARCHAR', 'bal_num': 'VARCHAR',
      'bal_juris': 'VARCHAR', 'sup_opp_cd': 'VARCHAR', 'memo_code': 'VARCHAR',
      'memo_refno': 'VARCHAR', 'bakref_tid': 'VARCHAR', 'xref_schnm': 'VARCHAR',
      'xref_match': 'VARCHAR', 'int_rate': 'VARCHAR', 'intr_cmteid': 'VARCHAR'
    },
    store_rejects = true, rejects_table = 'rcpt_csv_rejects', rejects_scan = 'rcpt_csv_reject_scans',
    ignore_errors = true, strict_mode = false
  )
  WHERE NOT rcpt_has_nul_byte(filing_id, amend_id, line_item, rec_type, form_type, tran_id, entity_cd,
    ctrib_naml, ctrib_namf, ctrib_namt, ctrib_nams, ctrib_city, ctrib_st, ctrib_zip4, ctrib_emp,
    ctrib_occ, ctrib_self, tran_type, rcpt_date, date_thru, amount, cum_ytd, cum_oth, ctrib_dscr,
    cmte_id, tres_naml, tres_namf, tres_namt, tres_nams, tres_city, tres_st, tres_zip4, intr_naml,
    intr_namf, intr_namt, intr_nams, intr_city, intr_st, intr_zip4, intr_emp, intr_occ, intr_self,
    cand_naml, cand_namf, cand_namt, cand_nams, office_cd, offic_dscr, juris_cd, juris_dscr, dist_no,
    off_s_h_cd, bal_name, bal_num, bal_juris, sup_opp_cd, memo_code, memo_refno, bakref_tid,
    xref_schnm, xref_match, int_rate, intr_cmteid)
) TO (getvariable('out_dir') || '/rcpt_cd.parquet') (FORMAT PARQUET);

-- Count NUL-byte rejects separately (no real line number available at
-- this stage; distinct from the store_rejects path above). Logged
-- without the raw line, same as every other reject.
CREATE OR REPLACE TABLE rcpt_nul_byte_rejects AS
  SELECT count(*) AS n FROM read_csv(
    getvariable('rcpt_tsv'),
    delim = '\t', header = true, quote = '', escape = '', null_padding = false,
    columns = {
      'filing_id': 'VARCHAR', 'amend_id': 'VARCHAR', 'line_item': 'VARCHAR',
      'rec_type': 'VARCHAR', 'form_type': 'VARCHAR', 'tran_id': 'VARCHAR',
      'entity_cd': 'VARCHAR', 'ctrib_naml': 'VARCHAR', 'ctrib_namf': 'VARCHAR',
      'ctrib_namt': 'VARCHAR', 'ctrib_nams': 'VARCHAR', 'ctrib_city': 'VARCHAR',
      'ctrib_st': 'VARCHAR', 'ctrib_zip4': 'VARCHAR', 'ctrib_emp': 'VARCHAR',
      'ctrib_occ': 'VARCHAR', 'ctrib_self': 'VARCHAR', 'tran_type': 'VARCHAR',
      'rcpt_date': 'VARCHAR', 'date_thru': 'VARCHAR', 'amount': 'VARCHAR',
      'cum_ytd': 'VARCHAR', 'cum_oth': 'VARCHAR', 'ctrib_dscr': 'VARCHAR',
      'cmte_id': 'VARCHAR', 'tres_naml': 'VARCHAR', 'tres_namf': 'VARCHAR',
      'tres_namt': 'VARCHAR', 'tres_nams': 'VARCHAR', 'tres_city': 'VARCHAR',
      'tres_st': 'VARCHAR', 'tres_zip4': 'VARCHAR', 'intr_naml': 'VARCHAR',
      'intr_namf': 'VARCHAR', 'intr_namt': 'VARCHAR', 'intr_nams': 'VARCHAR',
      'intr_city': 'VARCHAR', 'intr_st': 'VARCHAR', 'intr_zip4': 'VARCHAR',
      'intr_emp': 'VARCHAR', 'intr_occ': 'VARCHAR', 'intr_self': 'VARCHAR',
      'cand_naml': 'VARCHAR', 'cand_namf': 'VARCHAR', 'cand_namt': 'VARCHAR',
      'cand_nams': 'VARCHAR', 'office_cd': 'VARCHAR', 'offic_dscr': 'VARCHAR',
      'juris_cd': 'VARCHAR', 'juris_dscr': 'VARCHAR', 'dist_no': 'VARCHAR',
      'off_s_h_cd': 'VARCHAR', 'bal_name': 'VARCHAR', 'bal_num': 'VARCHAR',
      'bal_juris': 'VARCHAR', 'sup_opp_cd': 'VARCHAR', 'memo_code': 'VARCHAR',
      'memo_refno': 'VARCHAR', 'bakref_tid': 'VARCHAR', 'xref_schnm': 'VARCHAR',
      'xref_match': 'VARCHAR', 'int_rate': 'VARCHAR', 'intr_cmteid': 'VARCHAR'
    },
    ignore_errors = true, strict_mode = false
  )
  WHERE rcpt_has_nul_byte(filing_id, amend_id, line_item, rec_type, form_type, tran_id, entity_cd,
    ctrib_naml, ctrib_namf, ctrib_namt, ctrib_nams, ctrib_city, ctrib_st, ctrib_zip4, ctrib_emp,
    ctrib_occ, ctrib_self, tran_type, rcpt_date, date_thru, amount, cum_ytd, cum_oth, ctrib_dscr,
    cmte_id, tres_naml, tres_namf, tres_namt, tres_nams, tres_city, tres_st, tres_zip4, intr_naml,
    intr_namf, intr_namt, intr_nams, intr_city, intr_st, intr_zip4, intr_emp, intr_occ, intr_self,
    cand_naml, cand_namf, cand_namt, cand_nams, office_cd, offic_dscr, juris_cd, juris_dscr, dist_no,
    off_s_h_cd, bal_name, bal_num, bal_juris, sup_opp_cd, memo_code, memo_refno, bakref_tid,
    xref_schnm, xref_match, int_rate, intr_cmteid);

-- DuckDB's CSV reader can log the SAME physical line more than once in
-- the rejects table (observed: a MISSING COLUMNS line retried dozens of
-- times at different split points, e.g. the real 7 line-break-inside-
-- CTRIB_NAML pairs from the plan's Verified section logged 55 and 7
-- entries for their two halves) -- dedupe to one rejected-line entry per
-- distinct line number, or rcpt_rows_rejected would overcount.
CREATE OR REPLACE TABLE rcpt_rejects_log AS
  SELECT line AS line_number, any_value(column_name) AS column_name,
         any_value(error_type::VARCHAR || ': ' || error_message) AS reason
  FROM rcpt_csv_rejects
  GROUP BY line
UNION ALL
  SELECT NULL, NULL, 'contains a NUL byte (0x00), which Postgres text columns cannot store'
  FROM rcpt_nul_byte_rejects, generate_series(1, n) WHERE n > 0;

-- ===================== CVR_CAMPAIGN_DISCLOSURE_CD.TSV =====================

CREATE OR REPLACE TABLE cvr_csv_rejects AS SELECT * FROM (SELECT 1) WHERE false;

CREATE OR REPLACE MACRO cvr_has_nul_byte(filing_id, amend_id, rec_type, form_type, filer_id, entity_cd, filer_naml,
    filer_namf, filer_namt, filer_nams, report_num, rpt_date, stmt_type, late_rptno, from_date,
    thru_date, elect_date, filer_city, filer_st, filer_zip4, mail_city, mail_st, mail_zip4, tres_naml,
    tres_namf, tres_namt, tres_nams, tres_city, tres_st, tres_zip4, cmtte_type, control_yn, sponsor_yn,
    primfrm_yn, brdbase_yn, amendexp_1, amendexp_2, amendexp_3, rpt_att_cb, cmtte_id, reportname,
    rptfromdt, rptthrudt, emplbus_cb, bus_name, bus_city, bus_st, bus_zip4, bus_inter, busact_cb,
    busactvity, assoc_cb, assoc_int, other_cb, other_int, cand_naml, cand_namf, cand_namt, cand_nams,
    cand_city, cand_st, cand_zip4, bal_name, bal_num, bal_juris, office_cd, offic_dscr, juris_cd,
    juris_dscr, dist_no, off_s_h_cd, sup_opp_cd, employer, occupation, selfemp_cb, bal_id, cand_id) AS (
  position(chr(0) in concat_ws(chr(1), filing_id, amend_id, rec_type, form_type, filer_id, entity_cd,
    filer_naml, filer_namf, filer_namt, filer_nams, report_num, rpt_date, stmt_type, late_rptno,
    from_date, thru_date, elect_date, filer_city, filer_st, filer_zip4, mail_city, mail_st, mail_zip4,
    tres_naml, tres_namf, tres_namt, tres_nams, tres_city, tres_st, tres_zip4, cmtte_type, control_yn,
    sponsor_yn, primfrm_yn, brdbase_yn, amendexp_1, amendexp_2, amendexp_3, rpt_att_cb, cmtte_id,
    reportname, rptfromdt, rptthrudt, emplbus_cb, bus_name, bus_city, bus_st, bus_zip4, bus_inter,
    busact_cb, busactvity, assoc_cb, assoc_int, other_cb, other_int, cand_naml, cand_namf, cand_namt,
    cand_nams, cand_city, cand_st, cand_zip4, bal_name, bal_num, bal_juris, office_cd, offic_dscr,
    juris_cd, juris_dscr, dist_no, off_s_h_cd, sup_opp_cd, employer, occupation, selfemp_cb, bal_id,
    cand_id)) > 0
);

COPY (
  SELECT
    filing_id, amend_id, rec_type, form_type, filer_id, entity_cd, filer_naml,
    filer_namf, filer_namt, filer_nams, report_num, rpt_date, stmt_type,
    late_rptno, from_date, thru_date, elect_date, filer_city, filer_st,
    filer_zip4, mail_city, mail_st, mail_zip4, tres_naml, tres_namf, tres_namt,
    tres_nams, tres_city, tres_st, tres_zip4, cmtte_type, control_yn,
    sponsor_yn, primfrm_yn, brdbase_yn, amendexp_1, amendexp_2, amendexp_3,
    rpt_att_cb, cmtte_id, reportname, rptfromdt, rptthrudt, emplbus_cb,
    bus_name, bus_city, bus_st, bus_zip4, bus_inter, busact_cb, busactvity,
    assoc_cb, assoc_int, other_cb, other_int, cand_naml, cand_namf, cand_namt,
    cand_nams, cand_city, cand_st, cand_zip4, bal_name, bal_num, bal_juris,
    office_cd, offic_dscr, juris_cd, juris_dscr, dist_no, off_s_h_cd,
    sup_opp_cd, employer, occupation, selfemp_cb, bal_id, cand_id
    -- excluded (Decision 5, privacy): filer_phon, filer_fax, file_email,
    -- tres_phon, tres_fax, tres_email, cand_phon, cand_fax, cand_email
  FROM read_csv(
    getvariable('cvr_tsv'),
    delim = '\t', header = true, quote = '', escape = '', null_padding = false,
    columns = {
      'filing_id': 'VARCHAR', 'amend_id': 'VARCHAR', 'rec_type': 'VARCHAR',
      'form_type': 'VARCHAR', 'filer_id': 'VARCHAR', 'entity_cd': 'VARCHAR',
      'filer_naml': 'VARCHAR', 'filer_namf': 'VARCHAR', 'filer_namt': 'VARCHAR',
      'filer_nams': 'VARCHAR', 'report_num': 'VARCHAR', 'rpt_date': 'VARCHAR',
      'stmt_type': 'VARCHAR', 'late_rptno': 'VARCHAR', 'from_date': 'VARCHAR',
      'thru_date': 'VARCHAR', 'elect_date': 'VARCHAR', 'filer_city': 'VARCHAR',
      'filer_st': 'VARCHAR', 'filer_zip4': 'VARCHAR', 'filer_phon': 'VARCHAR',
      'filer_fax': 'VARCHAR', 'file_email': 'VARCHAR', 'mail_city': 'VARCHAR',
      'mail_st': 'VARCHAR', 'mail_zip4': 'VARCHAR', 'tres_naml': 'VARCHAR',
      'tres_namf': 'VARCHAR', 'tres_namt': 'VARCHAR', 'tres_nams': 'VARCHAR',
      'tres_city': 'VARCHAR', 'tres_st': 'VARCHAR', 'tres_zip4': 'VARCHAR',
      'tres_phon': 'VARCHAR', 'tres_fax': 'VARCHAR', 'tres_email': 'VARCHAR',
      'cmtte_type': 'VARCHAR', 'control_yn': 'VARCHAR', 'sponsor_yn': 'VARCHAR',
      'primfrm_yn': 'VARCHAR', 'brdbase_yn': 'VARCHAR', 'amendexp_1': 'VARCHAR',
      'amendexp_2': 'VARCHAR', 'amendexp_3': 'VARCHAR', 'rpt_att_cb': 'VARCHAR',
      'cmtte_id': 'VARCHAR', 'reportname': 'VARCHAR', 'rptfromdt': 'VARCHAR',
      'rptthrudt': 'VARCHAR', 'emplbus_cb': 'VARCHAR', 'bus_name': 'VARCHAR',
      'bus_city': 'VARCHAR', 'bus_st': 'VARCHAR', 'bus_zip4': 'VARCHAR',
      'bus_inter': 'VARCHAR', 'busact_cb': 'VARCHAR', 'busactvity': 'VARCHAR',
      'assoc_cb': 'VARCHAR', 'assoc_int': 'VARCHAR', 'other_cb': 'VARCHAR',
      'other_int': 'VARCHAR', 'cand_naml': 'VARCHAR', 'cand_namf': 'VARCHAR',
      'cand_namt': 'VARCHAR', 'cand_nams': 'VARCHAR', 'cand_city': 'VARCHAR',
      'cand_st': 'VARCHAR', 'cand_zip4': 'VARCHAR', 'cand_phon': 'VARCHAR',
      'cand_fax': 'VARCHAR', 'cand_email': 'VARCHAR', 'bal_name': 'VARCHAR',
      'bal_num': 'VARCHAR', 'bal_juris': 'VARCHAR', 'office_cd': 'VARCHAR',
      'offic_dscr': 'VARCHAR', 'juris_cd': 'VARCHAR', 'juris_dscr': 'VARCHAR',
      'dist_no': 'VARCHAR', 'off_s_h_cd': 'VARCHAR', 'sup_opp_cd': 'VARCHAR',
      'employer': 'VARCHAR', 'occupation': 'VARCHAR', 'selfemp_cb': 'VARCHAR',
      'bal_id': 'VARCHAR', 'cand_id': 'VARCHAR'
    },
    store_rejects = true, rejects_table = 'cvr_csv_rejects', rejects_scan = 'cvr_csv_reject_scans',
    ignore_errors = true, strict_mode = false
  )
  WHERE NOT cvr_has_nul_byte(filing_id, amend_id, rec_type, form_type, filer_id, entity_cd, filer_naml,
    filer_namf, filer_namt, filer_nams, report_num, rpt_date, stmt_type, late_rptno, from_date,
    thru_date, elect_date, filer_city, filer_st, filer_zip4, mail_city, mail_st, mail_zip4, tres_naml,
    tres_namf, tres_namt, tres_nams, tres_city, tres_st, tres_zip4, cmtte_type, control_yn, sponsor_yn,
    primfrm_yn, brdbase_yn, amendexp_1, amendexp_2, amendexp_3, rpt_att_cb, cmtte_id, reportname,
    rptfromdt, rptthrudt, emplbus_cb, bus_name, bus_city, bus_st, bus_zip4, bus_inter, busact_cb,
    busactvity, assoc_cb, assoc_int, other_cb, other_int, cand_naml, cand_namf, cand_namt, cand_nams,
    cand_city, cand_st, cand_zip4, bal_name, bal_num, bal_juris, office_cd, offic_dscr, juris_cd,
    juris_dscr, dist_no, off_s_h_cd, sup_opp_cd, employer, occupation, selfemp_cb, bal_id, cand_id)
) TO (getvariable('out_dir') || '/cvr_campaign_disclosure_cd.parquet') (FORMAT PARQUET);

CREATE OR REPLACE TABLE cvr_nul_byte_rejects AS
  SELECT count(*) AS n FROM read_csv(
    getvariable('cvr_tsv'),
    delim = '\t', header = true, quote = '', escape = '', null_padding = false,
    columns = {
      'filing_id': 'VARCHAR', 'amend_id': 'VARCHAR', 'rec_type': 'VARCHAR',
      'form_type': 'VARCHAR', 'filer_id': 'VARCHAR', 'entity_cd': 'VARCHAR',
      'filer_naml': 'VARCHAR', 'filer_namf': 'VARCHAR', 'filer_namt': 'VARCHAR',
      'filer_nams': 'VARCHAR', 'report_num': 'VARCHAR', 'rpt_date': 'VARCHAR',
      'stmt_type': 'VARCHAR', 'late_rptno': 'VARCHAR', 'from_date': 'VARCHAR',
      'thru_date': 'VARCHAR', 'elect_date': 'VARCHAR', 'filer_city': 'VARCHAR',
      'filer_st': 'VARCHAR', 'filer_zip4': 'VARCHAR', 'filer_phon': 'VARCHAR',
      'filer_fax': 'VARCHAR', 'file_email': 'VARCHAR', 'mail_city': 'VARCHAR',
      'mail_st': 'VARCHAR', 'mail_zip4': 'VARCHAR', 'tres_naml': 'VARCHAR',
      'tres_namf': 'VARCHAR', 'tres_namt': 'VARCHAR', 'tres_nams': 'VARCHAR',
      'tres_city': 'VARCHAR', 'tres_st': 'VARCHAR', 'tres_zip4': 'VARCHAR',
      'tres_phon': 'VARCHAR', 'tres_fax': 'VARCHAR', 'tres_email': 'VARCHAR',
      'cmtte_type': 'VARCHAR', 'control_yn': 'VARCHAR', 'sponsor_yn': 'VARCHAR',
      'primfrm_yn': 'VARCHAR', 'brdbase_yn': 'VARCHAR', 'amendexp_1': 'VARCHAR',
      'amendexp_2': 'VARCHAR', 'amendexp_3': 'VARCHAR', 'rpt_att_cb': 'VARCHAR',
      'cmtte_id': 'VARCHAR', 'reportname': 'VARCHAR', 'rptfromdt': 'VARCHAR',
      'rptthrudt': 'VARCHAR', 'emplbus_cb': 'VARCHAR', 'bus_name': 'VARCHAR',
      'bus_city': 'VARCHAR', 'bus_st': 'VARCHAR', 'bus_zip4': 'VARCHAR',
      'bus_inter': 'VARCHAR', 'busact_cb': 'VARCHAR', 'busactvity': 'VARCHAR',
      'assoc_cb': 'VARCHAR', 'assoc_int': 'VARCHAR', 'other_cb': 'VARCHAR',
      'other_int': 'VARCHAR', 'cand_naml': 'VARCHAR', 'cand_namf': 'VARCHAR',
      'cand_namt': 'VARCHAR', 'cand_nams': 'VARCHAR', 'cand_city': 'VARCHAR',
      'cand_st': 'VARCHAR', 'cand_zip4': 'VARCHAR', 'cand_phon': 'VARCHAR',
      'cand_fax': 'VARCHAR', 'cand_email': 'VARCHAR', 'bal_name': 'VARCHAR',
      'bal_num': 'VARCHAR', 'bal_juris': 'VARCHAR', 'office_cd': 'VARCHAR',
      'offic_dscr': 'VARCHAR', 'juris_cd': 'VARCHAR', 'juris_dscr': 'VARCHAR',
      'dist_no': 'VARCHAR', 'off_s_h_cd': 'VARCHAR', 'sup_opp_cd': 'VARCHAR',
      'employer': 'VARCHAR', 'occupation': 'VARCHAR', 'selfemp_cb': 'VARCHAR',
      'bal_id': 'VARCHAR', 'cand_id': 'VARCHAR'
    },
    ignore_errors = true, strict_mode = false
  )
  WHERE cvr_has_nul_byte(filing_id, amend_id, rec_type, form_type, filer_id, entity_cd, filer_naml,
    filer_namf, filer_namt, filer_nams, report_num, rpt_date, stmt_type, late_rptno, from_date,
    thru_date, elect_date, filer_city, filer_st, filer_zip4, mail_city, mail_st, mail_zip4, tres_naml,
    tres_namf, tres_namt, tres_nams, tres_city, tres_st, tres_zip4, cmtte_type, control_yn, sponsor_yn,
    primfrm_yn, brdbase_yn, amendexp_1, amendexp_2, amendexp_3, rpt_att_cb, cmtte_id, reportname,
    rptfromdt, rptthrudt, emplbus_cb, bus_name, bus_city, bus_st, bus_zip4, bus_inter, busact_cb,
    busactvity, assoc_cb, assoc_int, other_cb, other_int, cand_naml, cand_namf, cand_namt, cand_nams,
    cand_city, cand_st, cand_zip4, bal_name, bal_num, bal_juris, office_cd, offic_dscr, juris_cd,
    juris_dscr, dist_no, off_s_h_cd, sup_opp_cd, employer, occupation, selfemp_cb, bal_id, cand_id);

CREATE OR REPLACE TABLE cvr_rejects_log AS
  SELECT line AS line_number, any_value(column_name) AS column_name,
         any_value(error_type::VARCHAR || ': ' || error_message) AS reason
  FROM cvr_csv_rejects
  GROUP BY line
UNION ALL
  SELECT NULL, NULL, 'contains a NUL byte (0x00), which Postgres text columns cannot store'
  FROM cvr_nul_byte_rejects, generate_series(1, n) WHERE n > 0;

-- Report counts for this step (read via wc -l includes header; parquet
-- row counts are data rows only, i.e. physical lines minus 1 header minus
-- structural rejects).
SELECT 'rcpt_rows_parsed_ok' AS metric, count(*) AS value FROM read_parquet(getvariable('out_dir') || '/rcpt_cd.parquet')
UNION ALL
SELECT 'rcpt_rows_structural_reject', count(*) FROM rcpt_rejects_log
UNION ALL
SELECT 'cvr_rows_parsed_ok', count(*) FROM read_parquet(getvariable('out_dir') || '/cvr_campaign_disclosure_cd.parquet')
UNION ALL
SELECT 'cvr_rows_structural_reject', count(*) FROM cvr_rejects_log;
