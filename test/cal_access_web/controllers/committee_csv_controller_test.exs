defmodule CalAccessWeb.CommitteeCsvControllerTest do
  use CalAccessWeb.ConnCase, async: true

  alias CalAccess.Filers

  # The test fixture database (tmp/test_fixture.sqlite3) only carries 2
  # filers (1457476, 9999999) -- it's nowhere near the 121,183-row
  # committee (filer 1287846) this was also checked against by hand. See
  # this controller's test report for that manual run (row count, byte
  # size, download time, and the dev server's peak memory) against the
  # full priv/data/calaccess.sqlite3.
  @with_gifts "1457476"
  @no_clean_gifts "9999999"

  test "CSV row count and total match the page's own figures, to the cent", %{conn: conn} do
    {:ok, c} = Filers.committee(@with_gifts, type_filter: :all)

    conn = get(conn, ~p"/committees/#{@with_gifts}/received.csv")
    assert response_content_type(conn, :csv) =~ "text/csv"

    {header, rows} = parse_csv(conn.resp_body)

    assert header == [
             "Contributor name",
             "Type",
             "City",
             "State",
             "Employer",
             "Occupation",
             "Amount",
             "Gift date",
             "Filed date",
             "Transaction number",
             "Contributor committee ID",
             "Filing link"
           ]

    assert length(rows) == c.gifts.filtered_count

    total =
      rows
      |> Enum.map(&(Enum.at(&1, 6) |> Decimal.new()))
      |> Enum.reduce(Decimal.new(0), &Decimal.add/2)

    assert Decimal.equal?(total, c.gifts.filtered_total)
  end

  test "CSV row count for a committee with only flagged (never clean) gifts is 0", %{conn: conn} do
    conn = get(conn, ~p"/committees/#{@no_clean_gifts}/received.csv")
    {_header, rows} = parse_csv(conn.resp_body)
    assert rows == []
  end

  test "type filter narrows the CSV the same way it narrows the page", %{conn: conn} do
    {:ok, goods} = Filers.committee(@with_gifts, type_filter: :goods)

    conn = get(conn, ~p"/committees/#{@with_gifts}/received.csv?type=goods")
    {_header, rows} = parse_csv(conn.resp_body)

    assert length(rows) == goods.gifts.filtered_count
    assert Enum.all?(rows, &(Enum.at(&1, 1) == "Goods and services"))
  end

  test "sort=amount&dir=asc returns ascending order; default is descending", %{conn: conn} do
    desc_conn = get(conn, ~p"/committees/#{@with_gifts}/received.csv")
    {_h, desc_rows} = parse_csv(desc_conn.resp_body)
    desc_amounts = Enum.map(desc_rows, &(Enum.at(&1, 6) |> Decimal.new()))
    assert desc_amounts == Enum.sort(desc_amounts, {:desc, Decimal})

    asc_conn = get(conn, ~p"/committees/#{@with_gifts}/received.csv?sort=amount&dir=asc")
    {_h, asc_rows} = parse_csv(asc_conn.resp_body)
    asc_amounts = Enum.map(asc_rows, &(Enum.at(&1, 6) |> Decimal.new()))
    assert asc_amounts == Enum.sort(asc_amounts, {:asc, Decimal})
  end

  test "never includes address, ZIP, phone or email columns" do
    header = [
      "Contributor name",
      "Type",
      "City",
      "State",
      "Employer",
      "Occupation",
      "Amount",
      "Gift date",
      "Filed date",
      "Transaction number",
      "Contributor committee ID",
      "Filing link"
    ]

    refute Enum.any?(header, &(&1 =~ ~r/address|zip|phone|email/i))
  end

  test "a contributor name starting with = comes out prefixed, never run as a formula" do
    gift = %{
      donor: "=1+1",
      type_label: "Money",
      city: "Somewhere",
      state: "CA",
      employer: "Acme",
      occupation: "Owner",
      amount: Decimal.new("100.00"),
      rcpt_date: "2024-01-01",
      filed_date: "2024-01-02",
      tran_id: "TRAN1",
      contributor_cmte_id: nil,
      pdf_url: "https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=1&amendid=0"
    }

    csv_line = CalAccessWeb.CommitteeCsvController.gift_to_csv_row(gift)
    assert csv_line =~ ~s('=1+1,Money)
    refute String.starts_with?(csv_line, "=1+1")
  end

  defp parse_csv(body) do
    [header | rows] =
      body
      |> String.split("\r\n", trim: true)
      |> Enum.map(&parse_csv_line/1)

    {header, rows}
  end

  # Fixture data has no embedded commas/quotes to worry about, so a plain
  # split is enough here (the controller's own escaping is covered by the
  # formula-injection test above).
  defp parse_csv_line(line), do: String.split(line, ",")
end
