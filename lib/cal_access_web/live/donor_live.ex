defmodule CalAccessWeb.DonorLive do
  @moduledoc "One donor group: what they gave, grouped by who got it, largest first."
  use CalAccessWeb, :live_view
  alias CalAccess.Explore
  import CalAccessWeb.Format, only: [money: 1]

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    with {n, ""} <- Integer.parse(id),
         %{} = donor <- Explore.donor_group(n) do
      {:ok,
       socket
       |> assign(:donor, donor)
       |> assign(:recipients, Explore.donor_gifts_by_recipient(donor))
       |> assign(:error, nil)
       |> assign(:page_title, donor.name)}
    else
      _ -> {:ok, assign(socket, donor: nil, recipients: [], error: :not_found)}
    end
  rescue
    e ->
      require Logger
      Logger.error("donor page failed: #{Exception.message(e)}")
      {:ok, assign(socket, donor: nil, recipients: [], error: :failed)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} nav={:donors} full_width>
      <main style="padding:28px 40px 56px;max-width:860px" id="donor-page">
        <div :if={@error == :not_found} id="donor-not-found">
          <h1 style="margin:0 0 6px;font-size:30px;font-weight:800;color:var(--ca-navy)">
            No donor found
          </h1>
          <p style="color:var(--ca-muted)">
            Nothing is loaded under this id. <.link navigate={~p"/donors"}>Browse donors</.link>
          </p>
        </div>
        <div :if={@error == :failed} class="ca-notice" id="donor-error">
          This page did not load. Try again.
        </div>

        <%= if @donor do %>
          <div>
            <h1 style="margin:0 0 6px;font-size:30px;font-weight:800;color:var(--ca-navy)">
              {@donor.name}
            </h1>
            <p style="color:var(--ca-muted)">
              <.link :if={@donor.city} navigate={~p"/donors?city=#{@donor.city}"}>{@donor.city}</.link>
              <span :if={@donor.city && @donor.employer}>·</span>
              <.link
                :if={@donor.employer}
                navigate={~p"/donors?employer=#{@donor.employer}"}
              >{@donor.employer}</.link>
            </p>
            <p style="color:var(--ca-muted)">
              Grouped by exact name, city and employer as written. The same person or organization
              may appear under other spellings: <.link navigate={~p"/?q=#{@donor.name}"}>search this name</.link>.
            </p>
          </div>

          <div style="margin:16px 0" id="donor-total">
            <div style="font-weight:700">
              Itemized gifts we loaded, 2023-2024: {money(@donor.total)}
            </div>
            <div style="color:var(--ca-muted)">
              {@donor.gifts} gifts to {@donor.recipients} committees<span :if={@donor.flagged > 0}>, plus {@donor.flagged} flagged gifts not counted</span>.
            </div>
          </div>

          <div id="donor-recipients">
            <section :for={r <- @recipients} style="margin-bottom:28px">
              <h2 style="margin:0 0 10px;font-size:22px;font-weight:800;color:var(--ca-navy)">
                <%= if r.recipient_filer_id do %>
                  <.link navigate={~p"/committees/#{r.recipient_filer_id}"}>{r.recipient}</.link>
                <% else %>
                  {r.recipient}
                <% end %>
                <span style="font-weight:400;font-size:16px;color:var(--ca-muted);margin-left:8px">subtotal {money(
                  r.subtotal
                )}</span>
              </h2>
              <div class="ca-table-wrap">
                <table class="ca-data-table">
                  <thead>
                    <tr>
                      <th class="ca-amount">Amount</th><th>Date</th><th>PDF</th>
                    </tr>
                  </thead>
                  <tbody>
                    <tr :for={g <- r.clean_gifts}>
                      <td class="ca-amount">{money(g.amount)}</td>
                      <td>
                        {g.rcpt_date}
                        <span :if={g.date_may_be_typo} style="color:var(--ca-muted)">(may be a typo)</span>
                      </td>
                      <td><.link href={g.pdf_url} target="_blank">PDF</.link></td>
                    </tr>
                  </tbody>
                </table>
              </div>
              <div :if={r.flagged_gifts != []} style="margin-top:10px">
                <div style="font-weight:700;color:var(--ca-muted)">Flagged — not counted</div>
                <div class="ca-table-wrap" style="margin-top:6px">
                  <table class="ca-data-table">
                    <thead>
                      <tr>
                        <th class="ca-amount">Amount</th><th>Date</th><th>PDF</th>
                      </tr>
                    </thead>
                    <tbody>
                      <tr :for={g <- r.flagged_gifts}>
                        <td class="ca-amount">{money(g.amount)}</td>
                        <td>{g.rcpt_date} ({g.flag_label})</td>
                        <td><.link href={g.pdf_url} target="_blank">PDF</.link></td>
                      </tr>
                    </tbody>
                  </table>
                </div>
              </div>
            </section>
          </div>
        <% end %>
      </main>
    </Layouts.app>
    """
  end
end
