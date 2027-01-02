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
          row(
            "Donor search",
            "RCPT_CD, CVR_CAMPAIGN_DISCLOSURE_CD",
            :built,
            "filing-period date rule since 2027-01-01; 99.95% of filings match their reported Schedule A/C itemized lines"
          ),
          row("Committee page — contributions received, itemized", "same as above", :built, nil),
          row(
            "Committee page — contributor's own committee ID (link-through)",
            "RCPT_CD.CMTE_ID, resolved through filers / filer_xrefs",
            :built,
            "47,063 of 1,147,591 gifts carry one; 46,274 link to a filer, 789 (mostly FEC C00… numbers) show as plain text; blank stays blank"
          ),
          row(
            "Committee page — reported totals (Schedule A/C, lines 1-3)",
            "SMRY_CD",
            :built,
            nil
          ),
          row(
            "Committee page — cash on hand, loans",
            "SMRY_CD (other line items)",
            :built,
            "per filing, never summed across filings"
          ),
          row(
            "Committee page — contributions made",
            "EXPN_CD Schedule D (not RCPT_CD read backwards)",
            :built,
            "its own amendment-behavior check; filing set derived from CVR, not joined to `filings`"
          ),
          row(
            "Committee page — expenditures made (spending)",
            "EXPN_CD (3.16 GB)",
            :built,
            "Schedule E; Schedule G shown separately, never summed in"
          ),
          row(
            "Committee filing history — every filing, every form type",
            "FILER_FILINGS_CD",
            :built,
            "filings since 2015 only; all years measured 238.9MB, over the 150MB section budget"
          ),
          row(
            "Candidate page",
            "FILERNAME_CD, FILER_TO_FILER_TYPE_CD",
            :built,
            "office/party/district, other names on file, committees controlled " <>
              "(received/spent/cash, never summed), same-name candidates kept separate"
          ),
          row(
            "Candidate page — committee status",
            "FILERS status + termination date (effect_dt when TERMINATED)",
            :built,
            "not candidate_links.active, which only means the link row itself has no end date; " <>
              "checked on all 10,359 terminated linked committees"
          ),
          row(
            "Candidate page — race history",
            "F501_502_CD (16,488 statements, 12,055 candidates)",
            :built,
            "office, district, election year/type, accept spending limits"
          ),
          row(
            "Candidate page — won or lost each race",
            "checked F501_502_CD, FILER_TO_FILER_TYPE_CD, CVR_CAMPAIGN_DISCLOSURE_CD, " <>
              "FILER_LINKS_CD, LOOKUP_CODES_CD",
            :not_in_export,
            "listed as a gap, never invented"
          ),
          row(
            "Candidate ↔ committee linkage",
            "FILER_LINKS_CD",
            :built,
            "not CAND_ID: it's 0.19% filled on the cover page"
          ),
          row("Late contributions ≥$1,000 (Form 497)", "S497_CD (249 MB)", :built, nil),
          row(
            "Late independent expenditures made (Form 496)",
            "S496_CD",
            :built,
            "also still used internally to flag possible-duplicate gifts"
          ),
          row("Late independent expenditures received (Form 498)", "S498_CD", :built, nil),
          row(
            "Ballot measures — for/against committees",
            "CVR_CAMPAIGN_DISCLOSURE_CD cover-page fields (BALLOT_MEASURES_CD ends in 2006)",
            :built,
            "grouped only on number + place + election; no totals per measure; not yet checked against official filings"
          ),
          row(
            "Major donors, slate mailers, parties",
            "same filer tables, different FILER_TO_FILER_TYPE_CD",
            :need_a_look,
            "haven't confirmed how the real site treats these differently from an ordinary committee"
          ),
          row("Behested payments", "no matching table in this export", :not_in_export, nil),
          row(
            "Advanced search (donor, employer, city, amount, date, recipient)",
            "columns already on the loaded gifts, one trigram FTS over donor/employer/city/recipient",
            :built,
            "50 largest matches; same rows and rules as donor search; not yet checked against official filings"
          )
        ]
      },
      %{
        category: "Lobbying (a separate tree on the real site)",
        rows: [
          row(
            "Lobbyist / firm / employer registry",
            "LOBBYIST_FIRM1/2/3_CD, LOBBYIST_EMPLOYER1/2/3_CD, LOBBYIST_FIRM_EMPLOYER*_CD",
            :not_in_export,
            "every registry row in the export carries SESSION_ID 1999; firms and employers come from Form 625/635 cover pages instead"
          ),
          row(
            "Lobbying disclosure filings",
            "CVR_LOBBY_DISCLOSURE_CD (217 MB)",
            :built,
            "Forms 625 and 635 with a 2023-2024 reporting period; Forms 615 and 645 not loaded"
          ),
          row(
            "Payments to/from lobbying firms",
            "LPAY_CD, LEXP_CD, LOTH_CD, LATT_CD",
            :partial,
            "payments (LPAY_CD: F625P2 and F635P3B) built, both sides shown side by side; lobbying expenses and gifts (LEXP/LOTH/LATT) not loaded"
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
