defmodule CalAccess.Parity do
  @moduledoc """
  What `docs/parity.md` says, as data, so `/status` and the doc can't
  silently drift apart in meaning (the wording is kept in sync by hand;
  this module is the one place both draw from for what "built" means).
  """

  @type status :: :built | :partial | :not_built | :not_in_export | :need_a_look

  @spec sections() :: [%{category: String.t(), rows: [map()]}]
  def sections do
    [
      %{
        category: "Campaign finance",
        rows: [
          row("Donor search", "RCPT_CD, CVR_CAMPAIGN_DISCLOSURE_CD", :built, nil),
          row("Committee page — contributions received, itemized", "same as above", :built, nil),
          row(
            "Committee page — reported totals (Schedule A/C, lines 1-3)",
            "SMRY_CD",
            :built,
            nil
          ),
          row(
            "Committee page — cash on hand, loans",
            "SMRY_CD (other line items)",
            :not_built,
            nil
          ),
          row(
            "Committee page — contributions made",
            "RCPT_CD, read the other direction",
            :not_built,
            "needs its own amendment-behavior check, not reused from gifts received"
          ),
          row(
            "Committee page — expenditures made (spending)",
            "EXPN_CD (3.16 GB)",
            :not_built,
            nil
          ),
          row(
            "Committee filing history — every filing, every form type",
            "FILINGS_CD, FILER_FILINGS_CD, EFS_FILING_LOG_CD",
            :partial,
            "today only shows cover pages tied to a filing with a loaded gift row"
          ),
          row(
            "Candidate page",
            "FILERS_CD, FILERNAME_CD, FILER_TO_FILER_TYPE_CD",
            :not_built,
            nil
          ),
          row(
            "Candidate ↔ committee linkage",
            "FILER_LINKS_CD",
            :not_built,
            "not CAND_ID: it's 0.19% filled on the cover page"
          ),
          row("Late contributions ≥$1,000 (Form 497)", "S497_CD (249 MB)", :not_built, nil),
          row(
            "Late independent expenditures made (Form 496)",
            "S496_CD",
            :partial,
            "used only to flag possible duplicate gifts, never shown as its own page"
          ),
          row("Late independent expenditures received (Form 498)", "S498_CD", :not_built, nil),
          row("Ballot measures — for/against, totals", "BALLOT_MEASURES_CD", :not_built, nil),
          row(
            "Major donors, slate mailers, parties",
            "same filer tables, different FILER_TO_FILER_TYPE_CD",
            :need_a_look,
            "haven't confirmed how the real site treats these differently from an ordinary committee"
          ),
          row("Behested payments", "no matching table in this export", :not_in_export, nil),
          row(
            "Advanced search (employer, city, amount, date, recipient)",
            "NAMES_CD plus columns already in RCPT_CD",
            :not_built,
            "donor search today only matches the donor's own name"
          )
        ]
      },
      %{
        category: "Lobbying (a separate tree on the real site)",
        rows: [
          row(
            "Lobbyist / firm / employer registry",
            "LOBBYIST_FIRM1/2/3_CD, LOBBYIST_EMPLOYER1/2/3_CD, LOBBYIST_FIRM_EMPLOYER*_CD",
            :not_built,
            nil
          ),
          row("Lobbying disclosure filings", "CVR_LOBBY_DISCLOSURE_CD (217 MB)", :not_built, nil),
          row(
            "Payments to/from lobbying firms",
            "LPAY_CD, LEXP_CD, LOTH_CD, LATT_CD",
            :not_built,
            nil
          ),
          row(
            "Lobbyist contributions to candidates",
            "LOBBYIST_CONTRIBUTIONS1/2/3_CD",
            :not_built,
            nil
          )
        ]
      },
      %{
        category: "Site mechanics",
        rows: [
          row(
            "Raw data download",
            "the zip itself",
            :not_built,
            "linked from the footer instead"
          ),
          row(
            "Search across all sections at once",
            "n/a",
            :not_built,
            "would only make sense once more sections exist"
          )
        ]
      }
    ]
  end

  defp row(name, needs, status, note), do: %{name: name, needs: needs, status: status, note: note}

  @doc "Short label + badge class for a status atom, for the /status page."
  def label(:built), do: {"Built", "badge-success"}
  def label(:partial), do: {"Partial", "badge-warning"}
  def label(:not_built), do: {"Not built", "badge-ghost"}
  def label(:not_in_export), do: {"Not in export", "badge-error"}
  def label(:need_a_look), do: {"Need a look", "badge-info"}
end
