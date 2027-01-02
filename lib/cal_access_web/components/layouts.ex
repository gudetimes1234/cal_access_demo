defmodule CalAccessWeb.Layouts do
  @moduledoc """
  This module holds layouts and related functionality
  used by your application.
  """
  use CalAccessWeb, :html

  # Embed all files in layouts/* within this module.
  # The default root.html.heex file contains the HTML
  # skeleton of your application, namely HTML headers
  # and other static content.
  embed_templates "layouts/*"

  @doc """
  Renders your app layout.

  This function is typically invoked from every template,
  and it often contains your application menu, sidebar,
  or similar.

  ## Examples

      <Layouts.app flash={@flash}>
        <h1>Content</h1>
      </Layouts.app>

  """
  attr :flash, :map, required: true, doc: "the map of flash messages"

  attr :current_scope, :map,
    default: nil,
    doc: "the current [scope](https://phoenix.hexdocs.pm/scopes.html)"

  attr :nav, :atom,
    default: nil,
    doc: "which left-nav item to highlight as the current page; see @nav_items"

  attr :full_width, :boolean,
    default: false,
    doc:
      "use the full main-column width instead of the centered prose column (data tables need it)"

  slot :inner_block, required: true

  @repo_url "https://github.com/gudetimes1234/cal_access_demo"

  # One list drives both the desktop left-nav and the phone menu, so they
  # can never drift apart (prompt 23: "The left menu never moves or
  # changes" / prompt 24: same menu on every page). "How to use this" is
  # left out on purpose -- that page doesn't exist yet (prompt 23 part 3).
  @nav_items [
    {nil, [{:home, "Home", "/"}]},
    {"Campaign finance",
     [
       {:candidates, "Candidates", "/candidates"},
       {:measures, "Ballot measures", "/measures"},
       {:committees, "Committees", "/committees"},
       {:donors, "Donors", "/donors"},
       {:late, "Late filings", "/late"}
     ]},
    {"Lobbying",
     [
       {:lobbying_firms, "Lobbying firms", "/lobbying/firms"},
       {:lobbying_employers, "Employers who lobby", "/lobbying/employers"}
     ]},
    {"Help",
     [
       {:search, "Advanced search", "/search"},
       {:status, "What's built so far", "/status"}
     ]}
  ]

  def app(assigns) do
    assigns =
      assigns
      |> assign(:data_as_of, CalAccess.Meta.data_as_of())
      |> assign(:newest_loaded_filing_date, CalAccess.Meta.newest_loaded_filing_date())
      |> assign(:repo_url, @repo_url)
      |> assign(:nav_items, @nav_items)

    ~H"""
    <div class="ca-app">
      <p class="ca-bar">
        Unofficial. Built by volunteers from public records. Not a State of California website.
      </p>
      <header class="ca-header">
        <a href="/" class="ca-header-logo">CalAccess <span style="font-weight:400">unofficial</span></a>
        <form class="ca-header-search" action="/" method="get">
          <label for="top-search" class="sr-only">Search the site</label>
          <input id="top-search" type="search" name="q" placeholder="Search names" autocomplete="off" />
          <button type="submit">Search</button>
        </form>
      </header>
      <div class="ca-body">
        <%!-- Desktop: a plain, always-open <nav>, first in the DOM since
        it's the one that's actually visible above the phone breakpoint
        (see the @media rules in app.css). --%>
        <nav class="ca-nav ca-nav-desktop" aria-label="Main">
          <.nav_links items={@nav_items} current={@nav} />
        </nav>

        <%!-- Phone only: a native <details> disclosure, so Enter/Space and
        screen readers get real expand/collapse behavior for free. The
        .NavDrawer hook keeps the summary's aria-expanded in sync with
        @el.open (the <details> element doesn't expose that itself). Hidden
        above the phone breakpoint, so there's never two "Donors" links in
        the accessibility tree at once. --%>
        <details class="ca-nav-mobile" id="ca-nav-drawer" phx-hook=".NavDrawer">
          <summary class="ca-menu-toggle" aria-expanded="false">
            <svg
              aria-hidden="true"
              width="18"
              height="14"
              viewBox="0 0 18 14"
              stroke="currentColor"
              stroke-width="2"
            ><path d="M0 1h18M0 7h18M0 13h18" /></svg> Menu
          </summary>
          <nav class="ca-nav" aria-label="Main">
            <.nav_links items={@nav_items} current={@nav} />
          </nav>
        </details>
        <script :type={Phoenix.LiveView.ColocatedHook} name=".NavDrawer">
          export default {
            mounted() {
              this.el.addEventListener("toggle", () => {
                this.el.querySelector("summary")
                  .setAttribute("aria-expanded", this.el.open ? "true" : "false")
              })
            }
          }
        </script>

        <main class="ca-main">
          <div class={!@full_width && "max-w-3xl mx-auto px-6 py-8"}>
            {render_slot(@inner_block)}
          </div>
        </main>
      </div>
      <footer class="ca-footer" id="site-notice">
        <p style="max-width:720px">
          <strong>Unofficial.</strong>
          Not affiliated with or endorsed by the California Secretary of State. Built from the public <a href="https://campaignfinance.cdn.sos.ca.gov/dbwebexport.zip">CAL-ACCESS export</a>;
          the totals have not been fully checked against the official filings. Every gift links to its PDF.
          <span :if={@data_as_of}>
            Data as of {@data_as_of}, the day the Secretary of State generated this export (2023–2024 cycle).
            <span :if={@newest_loaded_filing_date}>
              Newest filing we loaded a gift from: {@newest_loaded_filing_date}.
            </span>
          </span>
        </p>
        <p>
          <a href={@repo_url}>Source and how to run it yourself</a>
          &middot; part of
          <a href="https://wecouldhavebuiltthat.github.io/projects/cal-access-replacement/">
            We Could've Built That
          </a>
        </p>
      </footer>
    </div>

    <.flash_group flash={@flash} />
    """
  end

  attr :items, :list, required: true
  attr :current, :atom, required: true

  defp nav_links(assigns) do
    ~H"""
    <%= for {section, items} <- @items do %>
      <p :if={section}>{section}</p>
      <a
        :for={{key, label, href} <- items}
        href={href}
        class={key == @current and "ca-on"}
        aria-current={key == @current && "page"}
      >
        {label}
      </a>
    <% end %>
    """
  end

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        calm
        title={gettext("Reconnecting")}
        phx-disconnected={
          show(".phx-client-error #client-error")
          |> JS.remove_attribute("hidden", to: ".phx-client-error #client-error")
        }
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("If this doesn't clear, refresh the page.")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={gettext("Something went wrong!")}
        phx-disconnected={
          show(".phx-server-error #server-error")
          |> JS.remove_attribute("hidden", to: ".phx-server-error #server-error")
        }
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end

  @doc """
  Provides dark vs light theme toggle based on themes defined in app.css.

  See <head> in root.html.heex which applies the theme before page load.
  """
  def theme_toggle(assigns) do
    ~H"""
    <div class="card relative flex flex-row items-center border-2 border-base-300 bg-base-300 rounded-full">
      <div class="absolute w-1/3 h-full rounded-full border-1 border-base-200 bg-base-100 brightness-200 left-0 [[data-theme=light]_&]:left-1/3 [[data-theme=dark]_&]:left-2/3 [[data-theme-source=system]_&]:!left-0 transition-[left]" />

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="system"
      >
        <.icon name="hero-computer-desktop-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="light"
      >
        <.icon name="hero-sun-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="dark"
      >
        <.icon name="hero-moon-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>
    </div>
    """
  end
end
