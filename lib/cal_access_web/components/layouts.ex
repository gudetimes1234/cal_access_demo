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

  slot :inner_block, required: true

  @repo_url "https://github.com/gudetimes1234/cal_access_demo"

  def app(assigns) do
    assigns =
      assigns
      |> assign(:data_as_of, CalAccess.Meta.data_as_of())
      |> assign(:newest_loaded_filing_date, CalAccess.Meta.newest_loaded_filing_date())
      |> assign(:repo_url, @repo_url)

    ~H"""
    <header class="navbar px-4 sm:px-6 lg:px-8 flex-wrap">
      <div class="flex-1">
        <a href="/" class="flex w-fit items-center gap-2">
          <span class="text-lg font-semibold">CalAccess unofficial</span>
        </a>
      </div>
      <%!-- Phones: the nav takes its own full row and wraps; never wider than the screen. --%>
      <div class="w-full sm:w-auto sm:flex-none min-w-0">
        <ul class="flex px-1 gap-x-4 gap-y-1 items-center flex-wrap" id="site-nav">
          <li><a href="/" class="link">Home</a></li>
          <li><a href="/donors" class="link">Donors</a></li>
          <li><a href="/committees" class="link">Committees</a></li>
          <li><a href="/candidates" class="link">Candidates</a></li>
          <li><a href="/late" class="link">Late filings</a></li>
          <li><a href="/measures" class="link">Measures</a></li>
          <li><a href="/lobbying" class="link">Lobbying</a></li>
          <li><a href="/search" class="link">Search</a></li>
          <li><a href="/status" class="link">Status</a></li>
          <li>
            <a href={@repo_url} class="btn btn-ghost" target="_blank" rel="noopener">Source on GitHub</a>
          </li>
          <li>
            <.theme_toggle />
          </li>
        </ul>
      </div>
    </header>

    <main class="px-4 py-10 sm:px-6 lg:px-8">
      <div class="mx-auto max-w-3xl space-y-4">
        {render_slot(@inner_block)}
      </div>
    </main>

    <footer class="px-4 py-8 sm:px-6 lg:px-8 text-sm opacity-70" id="site-notice">
      <div class="mx-auto max-w-3xl space-y-1">
        <p>
          <strong>Unofficial.</strong>
          Not affiliated with or endorsed by the California Secretary of State. Built from the public <a
            href="https://campaignfinance.cdn.sos.ca.gov/dbwebexport.zip"
            class="link"
          >CAL-ACCESS export</a>;
          the totals have not been fully checked against the official filings. Every gift links to its PDF.
        </p>
        <p :if={@data_as_of}>
          Data as of {@data_as_of}, the day the Secretary of State generated this export (2023–2024 cycle).
          <span :if={@newest_loaded_filing_date}>
            Newest filing we loaded a gift from: {@newest_loaded_filing_date}.
          </span>
        </p>
        <p>
          <a href={@repo_url} class="link">Source and how to run it yourself</a>
          &middot; part of
          <a
            href="https://wecouldhavebuiltthat.github.io/projects/cal-access-replacement/"
            class="link"
          >
            We Could've Built That
          </a>
        </p>
      </div>
    </footer>

    <.flash_group flash={@flash} />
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
        title={gettext("We can't find the internet")}
        phx-disconnected={
          show(".phx-client-error #client-error")
          |> JS.remove_attribute("hidden", to: ".phx-client-error #client-error")
        }
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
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
