defmodule OctomoctoWeb.Router do
  use OctomoctoWeb, :router

  import OctomoctoWeb.UserAuth
  import OctomoctoWeb.UnreadNotifications, only: [mark_guest_seen: 2]

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug OctomoctoWeb.DropInvalidReloadStatus
    plug :fetch_live_flash
    plug :put_root_layout, html: {OctomoctoWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_current_scope_for_user
    plug OctomoctoWeb.GuestName
    plug OctomoctoWeb.UnreadNotifications
    plug OctomoctoWeb.Locale, "en"
    plug OctomoctoWeb.LocaleRedirect
  end

  pipeline :portuguese do
    plug OctomoctoWeb.Locale, "pt"
  end

  pipeline :german do
    plug OctomoctoWeb.Locale, "de"
  end

  pipeline :russian do
    plug OctomoctoWeb.Locale, "ru"
  end

  pipeline :french do
    plug OctomoctoWeb.Locale, "fr"
  end

  pipeline :ukrainian do
    plug OctomoctoWeb.Locale, "uk"
  end

  pipeline :polish do
    plug OctomoctoWeb.Locale, "pl"
  end

  pipeline :italian do
    plug OctomoctoWeb.Locale, "it"
  end

  pipeline :spanish do
    plug OctomoctoWeb.Locale, "es"
  end

  pipeline :japanese do
    plug OctomoctoWeb.Locale, "ja"
  end

  pipeline :turkish do
    plug OctomoctoWeb.Locale, "tr"
  end

  pipeline :arabic do
    plug OctomoctoWeb.Locale, "ar"
  end

  pipeline :chinese do
    plug OctomoctoWeb.Locale, "zh"
  end

  pipeline :indonesian do
    plug OctomoctoWeb.Locale, "id"
  end

  pipeline :korean do
    plug OctomoctoWeb.Locale, "ko"
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", OctomoctoWeb do
    pipe_through :browser

    get "/privacy", PageController, :privacy
    get "/terms", PageController, :terms
    get "/donate", PageController, :donate
    get "/faq", PageController, :faq
    # The language switcher in the footer
    get "/locale/:locale", LocaleController, :switch
    get "/astronaut", AstronautController, :index
    post "/astronaut", AstronautController, :create
    get "/astronaut/:id", AstronautController, :show
    # The bar of banners sends each close, also for guests
    post "/banners/:id/close", BannerCloseController, :create

    # The front page updates its list of public games live. The
    # settings of a new game: a LiveView changes the settings without a page
    # load, so the page does not scroll to the top on each click.
    live_session :default,
      on_mount: [
        {OctomoctoWeb.UserAuth, :mount_current_scope},
        OctomoctoWeb.GamesPlayed,
        OctomoctoWeb.GuestName,
        OctomoctoWeb.Visitors,
        OctomoctoWeb.OnlineUsers,
        OctomoctoWeb.Notices,
        OctomoctoWeb.UnreadNotifications,
        {OctomoctoWeb.Locale, "en"},
        OctomoctoWeb.LocaleRedirect
      ] do
      live "/", HomeLive
      live "/daily", DailyHistoryLive
      live "/daily/:date", DailyDayLive
      live "/trains", TrainsLive, :index
      live "/trains/campaign", TrainsLive, :campaign
      live "/trains/lobby", TrainsLive, :lobby
      live "/nimble-mosaic", NimbleMosaicLive, :index
      live "/nimble-mosaic/lobby", NimbleMosaicLive, :lobby
      live "/memory", MemoryLive, :index
      live "/memory/campaign", MemoryLive, :campaign
      live "/memory/lobby", MemoryLive, :lobby
      live "/memory/:id", MemoryGameLive
      live "/set", SetGameLive, :index
      live "/set/lobby", SetGameLive, :lobby
      live "/sudoku", SudokuLive, :index
      live "/sudoku/lobby", SudokuLive, :lobby
      live "/echo", EchoLive, :index
      live "/echo/lobby", EchoLive, :lobby
      live "/mahjong", MahjongLive, :index
      live "/mahjong/lobby", MahjongLive, :lobby
      live "/overlap", OverlapLive, :index
      live "/overlap/lobby", OverlapLive, :lobby
      live "/afterglow", AfterglowLive, :index
      live "/afterglow/lobby", AfterglowLive, :lobby
      live "/schulte", SchulteLive, :index
      live "/schulte/lobby", SchulteLive, :lobby
      live "/graze", GrazeLive, :index
      live "/graze/lobby", GrazeLive, :lobby
      live "/whack", WhackLive, :index
      live "/whack/lobby", WhackLive, :lobby
      live "/stats", StatsLive
      live "/stats/:game", GameStatsLive
      live "/stats/languages/:language", LanguageStatsLive
      live "/players/:public_id", PlayerLive
      live "/players/:public_id/followers", PlayerFollowsLive, :followers
      live "/players/:public_id/following", PlayerFollowsLive, :following
    end

    # After the live routes, so that "campaign" and "lobby" are not game ids
    get "/trains/:id", TrainsController, :show
    get "/nimble-mosaic/:id", NimbleMosaicController, :show
    get "/schulte/:id", SchulteController, :show
    get "/set/:id", SetGameController, :show
    get "/sudoku/:id", SudokuController, :show
    get "/echo/:id", EchoController, :show
    get "/mahjong/:id", MahjongController, :show
    get "/overlap/:id", OverlapController, :show
    get "/afterglow/:id", AfterglowController, :show
    get "/graze/:id", GrazeController, :show
    get "/whack/:id", WhackController, :show
  end

  # The notifications in each language, the same as the English
  # `/notifications` below. Before the scopes of the languages, because
  # each one ends with a route for all other paths.
  for {locale, language} <- [
        pt: :portuguese,
        de: :german,
        ru: :russian,
        fr: :french,
        uk: :ukrainian,
        pl: :polish,
        it: :italian,
        es: :spanish,
        ja: :japanese,
        tr: :turkish,
        ar: :arabic,
        zh: :chinese,
        id: :indonesian,
        ko: :korean
      ] do
    scope "/#{locale}", OctomoctoWeb do
      pipe_through [:browser, language, :store_return_to_for_guest, :mark_guest_seen]

      live_session :"#{language}_notifications",
        session: {OctomoctoWeb.UnreadNotifications, :live_session, []},
        on_mount: [
          {OctomoctoWeb.UserAuth, :mount_current_scope},
          OctomoctoWeb.GamesPlayed,
          OctomoctoWeb.GuestName,
          OctomoctoWeb.Visitors,
          OctomoctoWeb.OnlineUsers,
          OctomoctoWeb.Notices,
          OctomoctoWeb.UnreadNotifications,
          {OctomoctoWeb.Locale, to_string(locale)}
        ] do
        live "/notifications", NotificationsLive
      end
    end
  end

  # The pages in Portuguese, in the same pipeline as the English pages. Only
  # the games with translations are here (see `OctomoctoWeb.Locale`). The
  # other URLs with the prefix go to the English pages.
  scope "/pt", OctomoctoWeb do
    pipe_through [:browser, :portuguese]

    live_session :portuguese,
      on_mount: [
        {OctomoctoWeb.UserAuth, :mount_current_scope},
        OctomoctoWeb.GamesPlayed,
        OctomoctoWeb.GuestName,
        OctomoctoWeb.Visitors,
        OctomoctoWeb.OnlineUsers,
        OctomoctoWeb.Notices,
        OctomoctoWeb.UnreadNotifications,
        {OctomoctoWeb.Locale, "pt"}
      ] do
      live "/", HomeLive
      live "/daily", DailyHistoryLive
      live "/daily/:date", DailyDayLive
      live "/memory", MemoryLive, :index
      live "/memory/campaign", MemoryLive, :campaign
      live "/memory/lobby", MemoryLive, :lobby
      live "/memory/:id", MemoryGameLive
      live "/echo", EchoLive, :index
      live "/echo/lobby", EchoLive, :lobby
      live "/set", SetGameLive, :index
      live "/set/lobby", SetGameLive, :lobby
      live "/trains", TrainsLive, :index
      live "/trains/campaign", TrainsLive, :campaign
      live "/trains/lobby", TrainsLive, :lobby
      live "/whack", WhackLive, :index
      live "/whack/lobby", WhackLive, :lobby
      live "/nimble-mosaic", NimbleMosaicLive, :index
      live "/nimble-mosaic/lobby", NimbleMosaicLive, :lobby
      live "/sudoku", SudokuLive, :index
      live "/sudoku/lobby", SudokuLive, :lobby
      live "/graze", GrazeLive, :index
      live "/graze/lobby", GrazeLive, :lobby
    end

    # After the live routes, so that "campaign" and "lobby" are not game ids
    get "/echo/:id", EchoController, :show
    get "/set/:id", SetGameController, :show
    get "/trains/:id", TrainsController, :show
    get "/whack/:id", WhackController, :show
    get "/nimble-mosaic/:id", NimbleMosaicController, :show
    get "/sudoku/:id", SudokuController, :show
    get "/graze/:id", GrazeController, :show

    get "/donate", PageController, :donate
    get "/faq", PageController, :faq
    get "/signin", UserSessionController, :new
    get "/reauth", UserSessionController, :reauth
    post "/signin", UserSessionController, :create

    get "/*path", LocaleController, :english
  end

  # The pages in German, the same as the pages in Portuguese
  scope "/de", OctomoctoWeb do
    pipe_through [:browser, :german]

    live_session :german,
      on_mount: [
        {OctomoctoWeb.UserAuth, :mount_current_scope},
        OctomoctoWeb.GamesPlayed,
        OctomoctoWeb.GuestName,
        OctomoctoWeb.Visitors,
        OctomoctoWeb.OnlineUsers,
        OctomoctoWeb.Notices,
        OctomoctoWeb.UnreadNotifications,
        {OctomoctoWeb.Locale, "de"}
      ] do
      live "/", HomeLive
      live "/daily", DailyHistoryLive
      live "/daily/:date", DailyDayLive
      live "/memory", MemoryLive, :index
      live "/memory/campaign", MemoryLive, :campaign
      live "/memory/lobby", MemoryLive, :lobby
      live "/memory/:id", MemoryGameLive
      live "/echo", EchoLive, :index
      live "/echo/lobby", EchoLive, :lobby
      live "/set", SetGameLive, :index
      live "/set/lobby", SetGameLive, :lobby
      live "/trains", TrainsLive, :index
      live "/trains/campaign", TrainsLive, :campaign
      live "/trains/lobby", TrainsLive, :lobby
      live "/whack", WhackLive, :index
      live "/whack/lobby", WhackLive, :lobby
      live "/nimble-mosaic", NimbleMosaicLive, :index
      live "/nimble-mosaic/lobby", NimbleMosaicLive, :lobby
      live "/sudoku", SudokuLive, :index
      live "/sudoku/lobby", SudokuLive, :lobby
      live "/graze", GrazeLive, :index
      live "/graze/lobby", GrazeLive, :lobby
    end

    # After the live routes, so that "campaign" and "lobby" are not game ids
    get "/echo/:id", EchoController, :show
    get "/set/:id", SetGameController, :show
    get "/trains/:id", TrainsController, :show
    get "/whack/:id", WhackController, :show
    get "/nimble-mosaic/:id", NimbleMosaicController, :show
    get "/sudoku/:id", SudokuController, :show
    get "/graze/:id", GrazeController, :show

    get "/donate", PageController, :donate
    get "/faq", PageController, :faq
    get "/signin", UserSessionController, :new
    get "/reauth", UserSessionController, :reauth
    post "/signin", UserSessionController, :create

    get "/*path", LocaleController, :english
  end

  # The pages in Russian, the same as the pages in Portuguese
  scope "/ru", OctomoctoWeb do
    pipe_through [:browser, :russian]

    live_session :russian,
      on_mount: [
        {OctomoctoWeb.UserAuth, :mount_current_scope},
        OctomoctoWeb.GamesPlayed,
        OctomoctoWeb.GuestName,
        OctomoctoWeb.Visitors,
        OctomoctoWeb.OnlineUsers,
        OctomoctoWeb.Notices,
        OctomoctoWeb.UnreadNotifications,
        {OctomoctoWeb.Locale, "ru"}
      ] do
      live "/", HomeLive
      live "/daily", DailyHistoryLive
      live "/daily/:date", DailyDayLive
      live "/memory", MemoryLive, :index
      live "/memory/campaign", MemoryLive, :campaign
      live "/memory/lobby", MemoryLive, :lobby
      live "/memory/:id", MemoryGameLive
      live "/echo", EchoLive, :index
      live "/echo/lobby", EchoLive, :lobby
      live "/set", SetGameLive, :index
      live "/set/lobby", SetGameLive, :lobby
      live "/trains", TrainsLive, :index
      live "/trains/campaign", TrainsLive, :campaign
      live "/trains/lobby", TrainsLive, :lobby
      live "/whack", WhackLive, :index
      live "/whack/lobby", WhackLive, :lobby
      live "/nimble-mosaic", NimbleMosaicLive, :index
      live "/nimble-mosaic/lobby", NimbleMosaicLive, :lobby
      live "/sudoku", SudokuLive, :index
      live "/sudoku/lobby", SudokuLive, :lobby
      live "/graze", GrazeLive, :index
      live "/graze/lobby", GrazeLive, :lobby
    end

    # After the live routes, so that "campaign" and "lobby" are not game ids
    get "/echo/:id", EchoController, :show
    get "/set/:id", SetGameController, :show
    get "/trains/:id", TrainsController, :show
    get "/whack/:id", WhackController, :show
    get "/nimble-mosaic/:id", NimbleMosaicController, :show
    get "/sudoku/:id", SudokuController, :show
    get "/graze/:id", GrazeController, :show

    get "/donate", PageController, :donate
    get "/faq", PageController, :faq
    get "/signin", UserSessionController, :new
    get "/reauth", UserSessionController, :reauth
    post "/signin", UserSessionController, :create

    get "/*path", LocaleController, :english
  end

  # The pages in French, the same as the pages in Portuguese
  scope "/fr", OctomoctoWeb do
    pipe_through [:browser, :french]

    live_session :french,
      on_mount: [
        {OctomoctoWeb.UserAuth, :mount_current_scope},
        OctomoctoWeb.GamesPlayed,
        OctomoctoWeb.GuestName,
        OctomoctoWeb.Visitors,
        OctomoctoWeb.OnlineUsers,
        OctomoctoWeb.Notices,
        OctomoctoWeb.UnreadNotifications,
        {OctomoctoWeb.Locale, "fr"}
      ] do
      live "/", HomeLive
      live "/daily", DailyHistoryLive
      live "/daily/:date", DailyDayLive
      live "/memory", MemoryLive, :index
      live "/memory/campaign", MemoryLive, :campaign
      live "/memory/lobby", MemoryLive, :lobby
      live "/memory/:id", MemoryGameLive
      live "/echo", EchoLive, :index
      live "/echo/lobby", EchoLive, :lobby
      live "/set", SetGameLive, :index
      live "/set/lobby", SetGameLive, :lobby
      live "/trains", TrainsLive, :index
      live "/trains/campaign", TrainsLive, :campaign
      live "/trains/lobby", TrainsLive, :lobby
      live "/whack", WhackLive, :index
      live "/whack/lobby", WhackLive, :lobby
      live "/nimble-mosaic", NimbleMosaicLive, :index
      live "/nimble-mosaic/lobby", NimbleMosaicLive, :lobby
      live "/sudoku", SudokuLive, :index
      live "/sudoku/lobby", SudokuLive, :lobby
      live "/graze", GrazeLive, :index
      live "/graze/lobby", GrazeLive, :lobby
    end

    # After the live routes, so that "campaign" and "lobby" are not game ids
    get "/echo/:id", EchoController, :show
    get "/set/:id", SetGameController, :show
    get "/trains/:id", TrainsController, :show
    get "/whack/:id", WhackController, :show
    get "/nimble-mosaic/:id", NimbleMosaicController, :show
    get "/sudoku/:id", SudokuController, :show
    get "/graze/:id", GrazeController, :show

    get "/donate", PageController, :donate
    get "/faq", PageController, :faq
    get "/signin", UserSessionController, :new
    get "/reauth", UserSessionController, :reauth
    post "/signin", UserSessionController, :create

    get "/*path", LocaleController, :english
  end

  # The pages in Ukrainian, the same as the pages in Portuguese
  scope "/uk", OctomoctoWeb do
    pipe_through [:browser, :ukrainian]

    live_session :ukrainian,
      on_mount: [
        {OctomoctoWeb.UserAuth, :mount_current_scope},
        OctomoctoWeb.GamesPlayed,
        OctomoctoWeb.GuestName,
        OctomoctoWeb.Visitors,
        OctomoctoWeb.OnlineUsers,
        OctomoctoWeb.Notices,
        OctomoctoWeb.UnreadNotifications,
        {OctomoctoWeb.Locale, "uk"}
      ] do
      live "/", HomeLive
      live "/daily", DailyHistoryLive
      live "/daily/:date", DailyDayLive
      live "/memory", MemoryLive, :index
      live "/memory/campaign", MemoryLive, :campaign
      live "/memory/lobby", MemoryLive, :lobby
      live "/memory/:id", MemoryGameLive
      live "/echo", EchoLive, :index
      live "/echo/lobby", EchoLive, :lobby
      live "/set", SetGameLive, :index
      live "/set/lobby", SetGameLive, :lobby
      live "/trains", TrainsLive, :index
      live "/trains/campaign", TrainsLive, :campaign
      live "/trains/lobby", TrainsLive, :lobby
      live "/whack", WhackLive, :index
      live "/whack/lobby", WhackLive, :lobby
      live "/nimble-mosaic", NimbleMosaicLive, :index
      live "/nimble-mosaic/lobby", NimbleMosaicLive, :lobby
      live "/sudoku", SudokuLive, :index
      live "/sudoku/lobby", SudokuLive, :lobby
      live "/graze", GrazeLive, :index
      live "/graze/lobby", GrazeLive, :lobby
    end

    # After the live routes, so that "campaign" and "lobby" are not game ids
    get "/echo/:id", EchoController, :show
    get "/set/:id", SetGameController, :show
    get "/trains/:id", TrainsController, :show
    get "/whack/:id", WhackController, :show
    get "/nimble-mosaic/:id", NimbleMosaicController, :show
    get "/sudoku/:id", SudokuController, :show
    get "/graze/:id", GrazeController, :show

    get "/donate", PageController, :donate
    get "/faq", PageController, :faq
    get "/signin", UserSessionController, :new
    get "/reauth", UserSessionController, :reauth
    post "/signin", UserSessionController, :create

    get "/*path", LocaleController, :english
  end

  # The pages in Polish, the same as the pages in Portuguese
  scope "/pl", OctomoctoWeb do
    pipe_through [:browser, :polish]

    live_session :polish,
      on_mount: [
        {OctomoctoWeb.UserAuth, :mount_current_scope},
        OctomoctoWeb.GamesPlayed,
        OctomoctoWeb.GuestName,
        OctomoctoWeb.Visitors,
        OctomoctoWeb.OnlineUsers,
        OctomoctoWeb.Notices,
        OctomoctoWeb.UnreadNotifications,
        {OctomoctoWeb.Locale, "pl"}
      ] do
      live "/", HomeLive
      live "/daily", DailyHistoryLive
      live "/daily/:date", DailyDayLive
      live "/memory", MemoryLive, :index
      live "/memory/campaign", MemoryLive, :campaign
      live "/memory/lobby", MemoryLive, :lobby
      live "/memory/:id", MemoryGameLive
      live "/echo", EchoLive, :index
      live "/echo/lobby", EchoLive, :lobby
      live "/set", SetGameLive, :index
      live "/set/lobby", SetGameLive, :lobby
      live "/trains", TrainsLive, :index
      live "/trains/campaign", TrainsLive, :campaign
      live "/trains/lobby", TrainsLive, :lobby
      live "/whack", WhackLive, :index
      live "/whack/lobby", WhackLive, :lobby
      live "/nimble-mosaic", NimbleMosaicLive, :index
      live "/nimble-mosaic/lobby", NimbleMosaicLive, :lobby
      live "/sudoku", SudokuLive, :index
      live "/sudoku/lobby", SudokuLive, :lobby
      live "/graze", GrazeLive, :index
      live "/graze/lobby", GrazeLive, :lobby
    end

    # After the live routes, so that "campaign" and "lobby" are not game ids
    get "/echo/:id", EchoController, :show
    get "/set/:id", SetGameController, :show
    get "/trains/:id", TrainsController, :show
    get "/whack/:id", WhackController, :show
    get "/nimble-mosaic/:id", NimbleMosaicController, :show
    get "/sudoku/:id", SudokuController, :show
    get "/graze/:id", GrazeController, :show

    get "/donate", PageController, :donate
    get "/faq", PageController, :faq
    get "/signin", UserSessionController, :new
    get "/reauth", UserSessionController, :reauth
    post "/signin", UserSessionController, :create

    get "/*path", LocaleController, :english
  end

  # The pages in Italian, the same as the pages in Portuguese
  scope "/it", OctomoctoWeb do
    pipe_through [:browser, :italian]

    live_session :italian,
      on_mount: [
        {OctomoctoWeb.UserAuth, :mount_current_scope},
        OctomoctoWeb.GamesPlayed,
        OctomoctoWeb.GuestName,
        OctomoctoWeb.Visitors,
        OctomoctoWeb.OnlineUsers,
        OctomoctoWeb.Notices,
        OctomoctoWeb.UnreadNotifications,
        {OctomoctoWeb.Locale, "it"}
      ] do
      live "/", HomeLive
      live "/daily", DailyHistoryLive
      live "/daily/:date", DailyDayLive
      live "/memory", MemoryLive, :index
      live "/memory/campaign", MemoryLive, :campaign
      live "/memory/lobby", MemoryLive, :lobby
      live "/memory/:id", MemoryGameLive
      live "/echo", EchoLive, :index
      live "/echo/lobby", EchoLive, :lobby
      live "/set", SetGameLive, :index
      live "/set/lobby", SetGameLive, :lobby
      live "/trains", TrainsLive, :index
      live "/trains/campaign", TrainsLive, :campaign
      live "/trains/lobby", TrainsLive, :lobby
      live "/whack", WhackLive, :index
      live "/whack/lobby", WhackLive, :lobby
      live "/nimble-mosaic", NimbleMosaicLive, :index
      live "/nimble-mosaic/lobby", NimbleMosaicLive, :lobby
      live "/sudoku", SudokuLive, :index
      live "/sudoku/lobby", SudokuLive, :lobby
      live "/graze", GrazeLive, :index
      live "/graze/lobby", GrazeLive, :lobby
    end

    # After the live routes, so that "campaign" and "lobby" are not game ids
    get "/echo/:id", EchoController, :show
    get "/set/:id", SetGameController, :show
    get "/trains/:id", TrainsController, :show
    get "/whack/:id", WhackController, :show
    get "/nimble-mosaic/:id", NimbleMosaicController, :show
    get "/sudoku/:id", SudokuController, :show
    get "/graze/:id", GrazeController, :show

    get "/donate", PageController, :donate
    get "/faq", PageController, :faq
    get "/signin", UserSessionController, :new
    get "/reauth", UserSessionController, :reauth
    post "/signin", UserSessionController, :create

    get "/*path", LocaleController, :english
  end

  # The pages in Spanish, the same as the pages in Portuguese
  scope "/es", OctomoctoWeb do
    pipe_through [:browser, :spanish]

    live_session :spanish,
      on_mount: [
        {OctomoctoWeb.UserAuth, :mount_current_scope},
        OctomoctoWeb.GamesPlayed,
        OctomoctoWeb.GuestName,
        OctomoctoWeb.Visitors,
        OctomoctoWeb.OnlineUsers,
        OctomoctoWeb.Notices,
        OctomoctoWeb.UnreadNotifications,
        {OctomoctoWeb.Locale, "es"}
      ] do
      live "/", HomeLive
      live "/daily", DailyHistoryLive
      live "/daily/:date", DailyDayLive
      live "/memory", MemoryLive, :index
      live "/memory/campaign", MemoryLive, :campaign
      live "/memory/lobby", MemoryLive, :lobby
      live "/memory/:id", MemoryGameLive
      live "/echo", EchoLive, :index
      live "/echo/lobby", EchoLive, :lobby
      live "/set", SetGameLive, :index
      live "/set/lobby", SetGameLive, :lobby
      live "/trains", TrainsLive, :index
      live "/trains/campaign", TrainsLive, :campaign
      live "/trains/lobby", TrainsLive, :lobby
      live "/whack", WhackLive, :index
      live "/whack/lobby", WhackLive, :lobby
      live "/nimble-mosaic", NimbleMosaicLive, :index
      live "/nimble-mosaic/lobby", NimbleMosaicLive, :lobby
      live "/sudoku", SudokuLive, :index
      live "/sudoku/lobby", SudokuLive, :lobby
      live "/graze", GrazeLive, :index
      live "/graze/lobby", GrazeLive, :lobby
    end

    # After the live routes, so that "campaign" and "lobby" are not game ids
    get "/echo/:id", EchoController, :show
    get "/set/:id", SetGameController, :show
    get "/trains/:id", TrainsController, :show
    get "/whack/:id", WhackController, :show
    get "/nimble-mosaic/:id", NimbleMosaicController, :show
    get "/sudoku/:id", SudokuController, :show
    get "/graze/:id", GrazeController, :show

    get "/donate", PageController, :donate
    get "/faq", PageController, :faq
    get "/signin", UserSessionController, :new
    get "/reauth", UserSessionController, :reauth
    post "/signin", UserSessionController, :create

    get "/*path", LocaleController, :english
  end

  # The pages in Japanese, the same as the pages in Portuguese
  scope "/ja", OctomoctoWeb do
    pipe_through [:browser, :japanese]

    live_session :japanese,
      on_mount: [
        {OctomoctoWeb.UserAuth, :mount_current_scope},
        OctomoctoWeb.GamesPlayed,
        OctomoctoWeb.GuestName,
        OctomoctoWeb.Visitors,
        OctomoctoWeb.OnlineUsers,
        OctomoctoWeb.Notices,
        OctomoctoWeb.UnreadNotifications,
        {OctomoctoWeb.Locale, "ja"}
      ] do
      live "/", HomeLive
      live "/daily", DailyHistoryLive
      live "/daily/:date", DailyDayLive
      live "/memory", MemoryLive, :index
      live "/memory/campaign", MemoryLive, :campaign
      live "/memory/lobby", MemoryLive, :lobby
      live "/memory/:id", MemoryGameLive
      live "/echo", EchoLive, :index
      live "/echo/lobby", EchoLive, :lobby
      live "/set", SetGameLive, :index
      live "/set/lobby", SetGameLive, :lobby
      live "/trains", TrainsLive, :index
      live "/trains/campaign", TrainsLive, :campaign
      live "/trains/lobby", TrainsLive, :lobby
      live "/whack", WhackLive, :index
      live "/whack/lobby", WhackLive, :lobby
      live "/nimble-mosaic", NimbleMosaicLive, :index
      live "/nimble-mosaic/lobby", NimbleMosaicLive, :lobby
      live "/sudoku", SudokuLive, :index
      live "/sudoku/lobby", SudokuLive, :lobby
      live "/graze", GrazeLive, :index
      live "/graze/lobby", GrazeLive, :lobby
    end

    # After the live routes, so that "campaign" and "lobby" are not game ids
    get "/echo/:id", EchoController, :show
    get "/set/:id", SetGameController, :show
    get "/trains/:id", TrainsController, :show
    get "/whack/:id", WhackController, :show
    get "/nimble-mosaic/:id", NimbleMosaicController, :show
    get "/sudoku/:id", SudokuController, :show
    get "/graze/:id", GrazeController, :show

    get "/donate", PageController, :donate
    get "/faq", PageController, :faq
    get "/signin", UserSessionController, :new
    get "/reauth", UserSessionController, :reauth
    post "/signin", UserSessionController, :create

    get "/*path", LocaleController, :english
  end

  # The pages in Turkish, the same as the pages in Portuguese
  scope "/tr", OctomoctoWeb do
    pipe_through [:browser, :turkish]

    live_session :turkish,
      on_mount: [
        {OctomoctoWeb.UserAuth, :mount_current_scope},
        OctomoctoWeb.GamesPlayed,
        OctomoctoWeb.GuestName,
        OctomoctoWeb.Visitors,
        OctomoctoWeb.OnlineUsers,
        OctomoctoWeb.Notices,
        OctomoctoWeb.UnreadNotifications,
        {OctomoctoWeb.Locale, "tr"}
      ] do
      live "/", HomeLive
      live "/daily", DailyHistoryLive
      live "/daily/:date", DailyDayLive
      live "/memory", MemoryLive, :index
      live "/memory/campaign", MemoryLive, :campaign
      live "/memory/lobby", MemoryLive, :lobby
      live "/memory/:id", MemoryGameLive
      live "/echo", EchoLive, :index
      live "/echo/lobby", EchoLive, :lobby
      live "/set", SetGameLive, :index
      live "/set/lobby", SetGameLive, :lobby
      live "/trains", TrainsLive, :index
      live "/trains/campaign", TrainsLive, :campaign
      live "/trains/lobby", TrainsLive, :lobby
      live "/whack", WhackLive, :index
      live "/whack/lobby", WhackLive, :lobby
      live "/nimble-mosaic", NimbleMosaicLive, :index
      live "/nimble-mosaic/lobby", NimbleMosaicLive, :lobby
      live "/sudoku", SudokuLive, :index
      live "/sudoku/lobby", SudokuLive, :lobby
      live "/graze", GrazeLive, :index
      live "/graze/lobby", GrazeLive, :lobby
    end

    # After the live routes, so that "campaign" and "lobby" are not game ids
    get "/echo/:id", EchoController, :show
    get "/set/:id", SetGameController, :show
    get "/trains/:id", TrainsController, :show
    get "/whack/:id", WhackController, :show
    get "/nimble-mosaic/:id", NimbleMosaicController, :show
    get "/sudoku/:id", SudokuController, :show
    get "/graze/:id", GrazeController, :show

    get "/donate", PageController, :donate
    get "/faq", PageController, :faq
    get "/signin", UserSessionController, :new
    get "/reauth", UserSessionController, :reauth
    post "/signin", UserSessionController, :create

    get "/*path", LocaleController, :english
  end

  # The pages in Arabic, the same as the pages in Portuguese
  scope "/ar", OctomoctoWeb do
    pipe_through [:browser, :arabic]

    live_session :arabic,
      on_mount: [
        {OctomoctoWeb.UserAuth, :mount_current_scope},
        OctomoctoWeb.GamesPlayed,
        OctomoctoWeb.GuestName,
        OctomoctoWeb.Visitors,
        OctomoctoWeb.OnlineUsers,
        OctomoctoWeb.Notices,
        OctomoctoWeb.UnreadNotifications,
        {OctomoctoWeb.Locale, "ar"}
      ] do
      live "/", HomeLive
      live "/daily", DailyHistoryLive
      live "/daily/:date", DailyDayLive
      live "/memory", MemoryLive, :index
      live "/memory/campaign", MemoryLive, :campaign
      live "/memory/lobby", MemoryLive, :lobby
      live "/memory/:id", MemoryGameLive
      live "/echo", EchoLive, :index
      live "/echo/lobby", EchoLive, :lobby
      live "/set", SetGameLive, :index
      live "/set/lobby", SetGameLive, :lobby
      live "/trains", TrainsLive, :index
      live "/trains/campaign", TrainsLive, :campaign
      live "/trains/lobby", TrainsLive, :lobby
      live "/whack", WhackLive, :index
      live "/whack/lobby", WhackLive, :lobby
      live "/nimble-mosaic", NimbleMosaicLive, :index
      live "/nimble-mosaic/lobby", NimbleMosaicLive, :lobby
      live "/sudoku", SudokuLive, :index
      live "/sudoku/lobby", SudokuLive, :lobby
      live "/graze", GrazeLive, :index
      live "/graze/lobby", GrazeLive, :lobby
    end

    # After the live routes, so that "campaign" and "lobby" are not game ids
    get "/echo/:id", EchoController, :show
    get "/set/:id", SetGameController, :show
    get "/trains/:id", TrainsController, :show
    get "/whack/:id", WhackController, :show
    get "/nimble-mosaic/:id", NimbleMosaicController, :show
    get "/sudoku/:id", SudokuController, :show
    get "/graze/:id", GrazeController, :show

    get "/donate", PageController, :donate
    get "/faq", PageController, :faq
    get "/signin", UserSessionController, :new
    get "/reauth", UserSessionController, :reauth
    post "/signin", UserSessionController, :create

    get "/*path", LocaleController, :english
  end

  # The pages in Chinese, the same as the pages in Portuguese
  scope "/zh", OctomoctoWeb do
    pipe_through [:browser, :chinese]

    live_session :chinese,
      on_mount: [
        {OctomoctoWeb.UserAuth, :mount_current_scope},
        OctomoctoWeb.GamesPlayed,
        OctomoctoWeb.GuestName,
        OctomoctoWeb.Visitors,
        OctomoctoWeb.OnlineUsers,
        OctomoctoWeb.Notices,
        OctomoctoWeb.UnreadNotifications,
        {OctomoctoWeb.Locale, "zh"}
      ] do
      live "/", HomeLive
      live "/daily", DailyHistoryLive
      live "/daily/:date", DailyDayLive
      live "/memory", MemoryLive, :index
      live "/memory/campaign", MemoryLive, :campaign
      live "/memory/lobby", MemoryLive, :lobby
      live "/memory/:id", MemoryGameLive
      live "/echo", EchoLive, :index
      live "/echo/lobby", EchoLive, :lobby
      live "/set", SetGameLive, :index
      live "/set/lobby", SetGameLive, :lobby
      live "/trains", TrainsLive, :index
      live "/trains/campaign", TrainsLive, :campaign
      live "/trains/lobby", TrainsLive, :lobby
      live "/whack", WhackLive, :index
      live "/whack/lobby", WhackLive, :lobby
      live "/nimble-mosaic", NimbleMosaicLive, :index
      live "/nimble-mosaic/lobby", NimbleMosaicLive, :lobby
      live "/sudoku", SudokuLive, :index
      live "/sudoku/lobby", SudokuLive, :lobby
      live "/graze", GrazeLive, :index
      live "/graze/lobby", GrazeLive, :lobby
    end

    # After the live routes, so that "campaign" and "lobby" are not game ids
    get "/echo/:id", EchoController, :show
    get "/set/:id", SetGameController, :show
    get "/trains/:id", TrainsController, :show
    get "/whack/:id", WhackController, :show
    get "/nimble-mosaic/:id", NimbleMosaicController, :show
    get "/sudoku/:id", SudokuController, :show
    get "/graze/:id", GrazeController, :show

    get "/donate", PageController, :donate
    get "/faq", PageController, :faq
    get "/signin", UserSessionController, :new
    get "/reauth", UserSessionController, :reauth
    post "/signin", UserSessionController, :create

    get "/*path", LocaleController, :english
  end

  # The pages in Indonesian, the same as the pages in Portuguese
  scope "/id", OctomoctoWeb do
    pipe_through [:browser, :indonesian]

    live_session :indonesian,
      on_mount: [
        {OctomoctoWeb.UserAuth, :mount_current_scope},
        OctomoctoWeb.GamesPlayed,
        OctomoctoWeb.GuestName,
        OctomoctoWeb.Visitors,
        OctomoctoWeb.OnlineUsers,
        OctomoctoWeb.Notices,
        OctomoctoWeb.UnreadNotifications,
        {OctomoctoWeb.Locale, "id"}
      ] do
      live "/", HomeLive
      live "/daily", DailyHistoryLive
      live "/daily/:date", DailyDayLive
      live "/memory", MemoryLive, :index
      live "/memory/campaign", MemoryLive, :campaign
      live "/memory/lobby", MemoryLive, :lobby
      live "/memory/:id", MemoryGameLive
      live "/echo", EchoLive, :index
      live "/echo/lobby", EchoLive, :lobby
      live "/set", SetGameLive, :index
      live "/set/lobby", SetGameLive, :lobby
      live "/trains", TrainsLive, :index
      live "/trains/campaign", TrainsLive, :campaign
      live "/trains/lobby", TrainsLive, :lobby
      live "/whack", WhackLive, :index
      live "/whack/lobby", WhackLive, :lobby
      live "/nimble-mosaic", NimbleMosaicLive, :index
      live "/nimble-mosaic/lobby", NimbleMosaicLive, :lobby
      live "/sudoku", SudokuLive, :index
      live "/sudoku/lobby", SudokuLive, :lobby
      live "/graze", GrazeLive, :index
      live "/graze/lobby", GrazeLive, :lobby
    end

    # After the live routes, so that "campaign" and "lobby" are not game ids
    get "/echo/:id", EchoController, :show
    get "/set/:id", SetGameController, :show
    get "/trains/:id", TrainsController, :show
    get "/whack/:id", WhackController, :show
    get "/nimble-mosaic/:id", NimbleMosaicController, :show
    get "/sudoku/:id", SudokuController, :show
    get "/graze/:id", GrazeController, :show

    get "/donate", PageController, :donate
    get "/faq", PageController, :faq
    get "/signin", UserSessionController, :new
    get "/reauth", UserSessionController, :reauth
    post "/signin", UserSessionController, :create

    get "/*path", LocaleController, :english
  end

  # The pages in Korean, the same as the pages in Portuguese
  scope "/ko", OctomoctoWeb do
    pipe_through [:browser, :korean]

    live_session :korean,
      on_mount: [
        {OctomoctoWeb.UserAuth, :mount_current_scope},
        OctomoctoWeb.GamesPlayed,
        OctomoctoWeb.GuestName,
        OctomoctoWeb.Visitors,
        OctomoctoWeb.OnlineUsers,
        OctomoctoWeb.Notices,
        OctomoctoWeb.UnreadNotifications,
        {OctomoctoWeb.Locale, "ko"}
      ] do
      live "/", HomeLive
      live "/daily", DailyHistoryLive
      live "/daily/:date", DailyDayLive
      live "/memory", MemoryLive, :index
      live "/memory/campaign", MemoryLive, :campaign
      live "/memory/lobby", MemoryLive, :lobby
      live "/memory/:id", MemoryGameLive
      live "/echo", EchoLive, :index
      live "/echo/lobby", EchoLive, :lobby
      live "/set", SetGameLive, :index
      live "/set/lobby", SetGameLive, :lobby
      live "/trains", TrainsLive, :index
      live "/trains/campaign", TrainsLive, :campaign
      live "/trains/lobby", TrainsLive, :lobby
      live "/whack", WhackLive, :index
      live "/whack/lobby", WhackLive, :lobby
      live "/nimble-mosaic", NimbleMosaicLive, :index
      live "/nimble-mosaic/lobby", NimbleMosaicLive, :lobby
      live "/sudoku", SudokuLive, :index
      live "/sudoku/lobby", SudokuLive, :lobby
      live "/graze", GrazeLive, :index
      live "/graze/lobby", GrazeLive, :lobby
    end

    # After the live routes, so that "campaign" and "lobby" are not game ids
    get "/echo/:id", EchoController, :show
    get "/set/:id", SetGameController, :show
    get "/trains/:id", TrainsController, :show
    get "/whack/:id", WhackController, :show
    get "/nimble-mosaic/:id", NimbleMosaicController, :show
    get "/sudoku/:id", SudokuController, :show
    get "/graze/:id", GrazeController, :show

    get "/donate", PageController, :donate
    get "/faq", PageController, :faq
    get "/signin", UserSessionController, :new
    get "/reauth", UserSessionController, :reauth
    post "/signin", UserSessionController, :create

    get "/*path", LocaleController, :english
  end

  # For deploys to check that the app is up
  # Only for admins. All other users, also guests, get a 404 page.
  scope "/admin", OctomoctoWeb.Admin do
    pipe_through [:browser, :require_admin]

    live_session :admin,
      on_mount: [
        {OctomoctoWeb.UserAuth, :mount_current_scope},
        OctomoctoWeb.GamesPlayed,
        OctomoctoWeb.Visitors,
        OctomoctoWeb.UnreadNotifications,
        {OctomoctoWeb.UserAuth, :require_admin}
      ] do
      live "/", DashboardLive
      live "/banners", BannersLive
      live "/banners/new", BannerFormLive, :new
      live "/banners/:id/edit", BannerFormLive, :edit
      live "/notifications", BroadcastsLive
      live "/notifications/new", BroadcastFormLive, :new
      live "/notifications/:id/edit", BroadcastFormLive, :edit
      live "/blocklist", BlocklistLive
      live "/traffic", TrafficLive
    end
  end

  scope "/", OctomoctoWeb do
    get "/health", HealthController, :show
  end

  # Vietnamese was removed. Its links can still be in search engines and in
  # shared games.
  scope "/vi", OctomoctoWeb do
    get "/*path", LocaleController, :removed
  end

  # For search engines. Not in the :browser pipeline, because it accepts only html.
  scope "/", OctomoctoWeb do
    get "/sitemap.xml", SitemapController, :show
  end

  # Other scopes may use custom stacks.
  # scope "/api", OctomoctoWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:octomocto, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: OctomoctoWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end

  ## Authentication routes

  scope "/", OctomoctoWeb do
    pipe_through [:browser, :require_authenticated_user]

    put "/settings", UserSettingsController, :update
    get "/settings/confirm-email/:token", UserSettingsController, :confirm_email
    get "/settings/telegram", UserSettingsController, :connect_telegram
  end

  # Pages of signed-in users that a guest also can open from the menu. A
  # guest sees what the page gives after sign-in, and the sign-in forms.
  # In English only, as the profile pages.
  scope "/", OctomoctoWeb do
    pipe_through [:browser, :store_return_to_for_guest]

    get "/settings", UserSettingsController, :edit
    get "/profile", ProfileController, :show
  end

  # The notifications of users and guests. Opening the page reads them all.
  # The pages in the other languages are above.
  scope "/", OctomoctoWeb do
    pipe_through [:browser, :store_return_to_for_guest, :mark_guest_seen]

    live_session :authenticated,
      session: {OctomoctoWeb.UnreadNotifications, :live_session, []},
      on_mount: [
        {OctomoctoWeb.UserAuth, :mount_current_scope},
        OctomoctoWeb.GamesPlayed,
        OctomoctoWeb.GuestName,
        OctomoctoWeb.Visitors,
        OctomoctoWeb.OnlineUsers,
        OctomoctoWeb.Notices,
        OctomoctoWeb.UnreadNotifications,
        {OctomoctoWeb.Locale, "en"}
      ] do
      live "/notifications", NotificationsLive
    end
  end

  scope "/", OctomoctoWeb do
    pipe_through [:browser]

    get "/signin", UserSessionController, :new
    get "/reauth", UserSessionController, :reauth
    get "/signin/:token", UserSessionController, :confirm
    post "/signin", UserSessionController, :create
    get "/auth/telegram", UserSessionController, :telegram
    get "/auth/google", UserSessionController, :google
    get "/auth/google/callback", UserSessionController, :google_callback
    delete "/signout", UserSessionController, :delete
  end
end
