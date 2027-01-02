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
          <h1 style="font-size:26px;font-weight:800;color:var(--ca-navy)">No donor found</h1>
          <p class="text-sm opacity-70">
            Nothing is loaded under this id.
            <.link navigate={~p"/donors"} class="link">Browse donors</.link>
          </p>
        </div>
        <div :if={@error == :failed} id="donor-error">This page did not load. Try again.</div>

        <%= if @donor do %>
          <div>
            <h1 class="text-2xl font-semibold">{@donor.name}</h1>
            <p class="text-sm opacity-70">
              <.link :if={@donor.city} navigate={~p"/donors?city=#{@donor.city}"} class="link">{@donor.city}</.link>
              <span :if={@donor.city && @donor.employer}>·</span>
              <.link
                :if={@donor.employer}
                navigate={~p"/donors?employer=#{@donor.employer}"}
                class="link"
              >{@donor.employer}</.link>
            </p>
            <p class="text-sm opacity-70">
              Grouped by exact name, city and employer as written. The same person or organization
              may appear under other spellings: <.link navigate={~p"/?q=#{@donor.name}"} class="link">search this name</.link>.
            </p>
          </div>

          <div class="text-sm" id="donor-total">
            <div class="font-medium">Itemized gifts we loaded, 2023-2024: {money(@donor.total)}</div>
            <div class="opacity-70">
              {@donor.gifts} gifts to {@donor.recipients} committees<span :if={@donor.flagged > 0}>, plus {@donor.flagged} flagged gifts not counted</span>.
            </div>
          </div>

          <div class="space-y-6" id="donor-recipients">
            <div :for={r <- @recipients} class="border rounded p-4 space-y-2">
              <div class="font-semibold">
                <%= if r.recipient_filer_id do %>
                  <.link navigate={~p"/committees/#{r.recipient_filer_id}"} class="link">{r.recipient}</.link>
                <% else %>
                  {r.recipient}
                <% end %>
                <span class="font-normal text-sm opacity-70 ml-2">subtotal {money(r.subtotal)}</span>
              </div>
              <ul class="list-disc list-inside text-sm space-y-1">
                <li :for={g <- r.clean_gifts}>
                  {money(g.amount)} on {g.rcpt_date}
                  <span :if={g.date_may_be_typo} class="opacity-70">(may be a typo)</span>
                  — <.link href={g.pdf_url} target="_blank" class="link">PDF</.link>
                </li>
              </ul>
              <div :if={r.flagged_gifts != []} class="space-y-1">
                <div class="text-sm font-medium opacity-70">Flagged — not counted above</div>
                <ul class="list-disc list-inside text-sm space-y-1 opacity-70">
                  <li :for={g <- r.flagged_gifts}>
                    {money(g.amount)} on {g.rcpt_date} ({g.flag_label}) —
                    <.link href={g.pdf_url} target="_blank" class="link">PDF</.link>
                  </li>
                </ul>
              </div>
            </div>
          </div>
        <% end %>
      </main>
    </Layouts.app>
    """
  end
end
