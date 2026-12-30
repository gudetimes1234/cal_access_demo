defmodule CalAccess.Ingest.Columns do
  @moduledoc """
  Single source of truth for the CalAccess RCPT_CD and
  CVR_CAMPAIGN_DISCLOSURE_CD TSV layouts: the expected header names (in
  order), the staging column lists, which CVR columns are privacy columns
  to drop, and the required-field checks done while reading each line.
  """

  @rcpt_header ~w(
    FILING_ID AMEND_ID LINE_ITEM REC_TYPE FORM_TYPE TRAN_ID ENTITY_CD
    CTRIB_NAML CTRIB_NAMF CTRIB_NAMT CTRIB_NAMS CTRIB_CITY CTRIB_ST
    CTRIB_ZIP4 CTRIB_EMP CTRIB_OCC CTRIB_SELF TRAN_TYPE RCPT_DATE
    DATE_THRU AMOUNT CUM_YTD CUM_OTH CTRIB_DSCR CMTE_ID TRES_NAML
    TRES_NAMF TRES_NAMT TRES_NAMS TRES_CITY TRES_ST TRES_ZIP4 INTR_NAML
    INTR_NAMF INTR_NAMT INTR_NAMS INTR_CITY INTR_ST INTR_ZIP4 INTR_EMP
    INTR_OCC INTR_SELF CAND_NAML CAND_NAMF CAND_NAMT CAND_NAMS OFFICE_CD
    OFFIC_DSCR JURIS_CD JURIS_DSCR DIST_NO OFF_S_H_CD BAL_NAME BAL_NUM
    BAL_JURIS SUP_OPP_CD MEMO_CODE MEMO_REFNO BAKREF_TID XREF_SCHNM
    XREF_MATCH INT_RATE INTR_CMTEID
  )

  @cvr_header ~w(
    FILING_ID AMEND_ID REC_TYPE FORM_TYPE FILER_ID ENTITY_CD FILER_NAML
    FILER_NAMF FILER_NAMT FILER_NAMS REPORT_NUM RPT_DATE STMT_TYPE
    LATE_RPTNO FROM_DATE THRU_DATE ELECT_DATE FILER_CITY FILER_ST
    FILER_ZIP4 FILER_PHON FILER_FAX FILE_EMAIL MAIL_CITY MAIL_ST
    MAIL_ZIP4 TRES_NAML TRES_NAMF TRES_NAMT TRES_NAMS TRES_CITY TRES_ST
    TRES_ZIP4 TRES_PHON TRES_FAX TRES_EMAIL CMTTE_TYPE CONTROL_YN
    SPONSOR_YN PRIMFRM_YN BRDBASE_YN AMENDEXP_1 AMENDEXP_2 AMENDEXP_3
    RPT_ATT_CB CMTTE_ID REPORTNAME RPTFROMDT RPTTHRUDT EMPLBUS_CB
    BUS_NAME BUS_CITY BUS_ST BUS_ZIP4 BUS_INTER BUSACT_CB BUSACTVITY
    ASSOC_CB ASSOC_INT OTHER_CB OTHER_INT CAND_NAML CAND_NAMF CAND_NAMT
    CAND_NAMS CAND_CITY CAND_ST CAND_ZIP4 CAND_PHON CAND_FAX CAND_EMAIL
    BAL_NAME BAL_NUM BAL_JURIS OFFICE_CD OFFIC_DSCR JURIS_CD JURIS_DSCR
    DIST_NO OFF_S_H_CD SUP_OPP_CD EMPLOYER OCCUPATION SELFEMP_CB BAL_ID
    CAND_ID
  )

  @cvr_privacy_columns ~w(
    FILER_PHON FILER_FAX FILE_EMAIL TRES_PHON TRES_FAX TRES_EMAIL
    CAND_PHON CAND_FAX CAND_EMAIL
  )

  def rcpt_header, do: @rcpt_header
  def cvr_header, do: @cvr_header
  def cvr_privacy_columns, do: @cvr_privacy_columns

  @doc "The indexes (0-based) into a raw CVR field list that are privacy columns, to drop."
  def cvr_privacy_indexes do
    @cvr_header
    |> Enum.with_index()
    |> Enum.filter(fn {name, _i} -> name in @cvr_privacy_columns end)
    |> Enum.map(fn {_name, i} -> i end)
    |> MapSet.new()
  end

  @doc "Staging column names (lowercase, in order) for the given kind, excluding ingest_run_id/line_number."
  def staging_columns(:rcpt), do: Enum.map(@rcpt_header, &String.downcase/1)

  def staging_columns(:cvr) do
    privacy = MapSet.new(@cvr_privacy_columns)

    @cvr_header
    |> Enum.reject(&(&1 in privacy))
    |> Enum.map(&String.downcase/1)
  end

  @doc "A parse-time spec for the given kind: expected field count and which key checks to run."
  def spec(:rcpt) do
    %{
      kind: :rcpt,
      expected_fields: length(@rcpt_header),
      filing_id_index: Enum.find_index(@rcpt_header, &(&1 == "FILING_ID")),
      amend_id_index: Enum.find_index(@rcpt_header, &(&1 == "AMEND_ID")),
      line_item_index: Enum.find_index(@rcpt_header, &(&1 == "LINE_ITEM")),
      drop_indexes: MapSet.new()
    }
  end

  def spec(:cvr) do
    %{
      kind: :cvr,
      expected_fields: length(@cvr_header),
      filing_id_index: Enum.find_index(@cvr_header, &(&1 == "FILING_ID")),
      amend_id_index: Enum.find_index(@cvr_header, &(&1 == "AMEND_ID")),
      line_item_index: nil,
      drop_indexes: cvr_privacy_indexes()
    }
  end
end
