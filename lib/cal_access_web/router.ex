defmodule CalAccessWeb.Router do
  use CalAccessWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {CalAccessWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug CalAccessWeb.Plugs.BlockBots
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", CalAccessWeb do
    pipe_through :browser

    live "/", DonorSearchLive, :index
    get "/committees/:filer_id/received.csv", CommitteeCsvController, :received
    live "/committees/:filer_id", CommitteeLive, :show
    live "/committees/:filer_id/:view", CommitteeLive, :show
    get "/status", StatusController, :index

    # -- filing_history --
    live "/filings/:filer_id", FilingHistoryLive, :show
    # -- end filing_history --

    # -- candidates --
    live "/candidates", CandidateSearchLive, :index
    live "/candidates/:filer_id", CandidateLive, :show
    # -- end candidates --

    # -- late_filings --
    live "/late", LateFilingsLive, :index
    # -- end late_filings --

    # -- ballot_measures --
    live "/measures", BallotMeasuresLive, :index
    live "/measures/:key", BallotMeasuresLive, :show
    live "/lobbying", LobbyingLive, :index
    live "/lobbying/firms", LobbyingLive, :firms
    live "/lobbying/firms/:id", LobbyingLive, :firm
    live "/lobbying/employers", LobbyingLive, :employers
    live "/lobbying/employers/:id", LobbyingLive, :employer
    # -- end ballot_measures --

    # -- advanced_search --
    live "/search", AdvancedSearchLive, :index

    # Browse without typing (prompts/21-explore-by-clicking.md).
    live "/donors", BrowseLive, :donors
    live "/donors/:id", DonorLive, :show
    live "/committees", BrowseLive, :committees
    live "/cities", BrowseLive, :cities
    live "/employers", BrowseLive, :employers
    live "/parties", BrowseLive, :parties
    get "/surprise", SurpriseController, :index
    # -- end advanced_search --
  end

  # Other scopes may use custom stacks.
  # scope "/api", CalAccessWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:cal_access, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: CalAccessWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end
end
