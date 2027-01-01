defmodule CalAccess.FilingHistoryTest do
  use ExUnit.Case, async: true

  alias CalAccess.FilingHistory

  test "filing 2827541 amend 0 and 1 are both listed, amend 1 is the latest" do
    result = FilingHistory.for_filer("1457476")
    assert result.total_count == 35

    # 10 per page now, so walk every page before filtering.
    all_rows =
      Enum.flat_map(1..result.total_pages, fn page ->
        FilingHistory.for_filer("1457476", page).rows
      end)

    assert length(all_rows) == 35
    rows = Enum.filter(all_rows, &(&1.filing_id == "2827541"))
    assert Enum.sort(Enum.map(rows, & &1.amend_id)) == [0, 1]

    amend1 = Enum.find(rows, &(&1.amend_id == 1))
    assert amend1.is_latest
    assert amend1.form_label == "Form 460 — Recipient Committee Campaign Statement"

    assert amend1.pdf_url ==
             "https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=2827541&amendid=1"

    amend0 = Enum.find(rows, &(&1.amend_id == 0))
    refute amend0.is_latest
  end

  test "newest filing first, paged 10 per page" do
    result = FilingHistory.for_filer("1457476")
    assert result.per_page == 10
    assert result.total_pages == 4

    dates =
      result.rows
      |> Enum.map(& &1.filing_date)
      |> Enum.reject(&is_nil/1)

    assert dates == Enum.sort(dates, :desc)
  end

  test "a filer with no rows returns an empty list, not an error" do
    result = FilingHistory.for_filer("0")
    assert result.rows == []
    assert result.total_count == 0
  end

  test "form_label falls back to a generic label for an unknown form code" do
    assert FilingHistory.form_label("F999") == "Form 999"
    assert FilingHistory.form_label(nil) == "(no form on record)"
  end
end
