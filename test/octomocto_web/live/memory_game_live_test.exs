defmodule OctomoctoWeb.MemoryGameLiveTest do
  use OctomoctoWeb.ConnCase

  import Phoenix.LiveViewTest
  require Phoenix.ChannelTest

  alias Octomocto.{Memory, Notices}

  defp create_game(players \\ 1) do
    Memory.create_game(%{
      theme: "monsters",
      set: 2,
      cards: 16,
      bombs: 0,
      players: players,
      public: true,
      local: false
    })
  end

  test "has the mount node for the game, which LiveView does not change", %{conn: conn} do
    id = create_game()

    for query <- ["", "?watch=1", "?from=lobby"] do
      {:ok, view, _html} = live(conn, "/memory/#{id}" <> query)

      assert has_element?(
               view,
               "#memory-main[phx-update=ignore][data-game-id='#{id}'][data-index-url='/memory']"
             )
    end
  end

  test "the first page load has the Elm code, and the page is not for search engines",
       %{conn: conn} do
    document = conn |> get(~p"/memory/#{create_game()}") |> html_response(200)
    document = LazyHTML.from_document(document)

    [elm_src] = document |> LazyHTML.query("#memory-main") |> LazyHTML.attribute("data-elm-src")

    assert elm_src in (document |> LazyHTML.query("head script") |> LazyHTML.attribute("src"))
    assert Enum.count(LazyHTML.query(document, "head meta[name=robots][content=noindex]")) == 1
  end

  test "a page in a different language gives its texts and links to the game", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/pt/memory/#{create_game()}")

    main = view |> element("#memory-main") |> render() |> LazyHTML.from_fragment()

    assert LazyHTML.attribute(main, "data-index-url") == ["/pt/memory"]
    assert ["/pt/memory?" <> _] = LazyHTML.attribute(main, "data-settings-url")
    [texts] = LazyHTML.attribute(main, "data-texts")
    assert Jason.decode!(texts)["Play again"] == "Jogar de novo"
  end

  test "a game that does not exist goes to the settings, which keep the link source",
       %{conn: conn} do
    conn = get(conn, ~p"/memory/unknown?utm_source=pairs.one&watch=1")

    assert redirected_to(conn) == ~p"/memory?utm_source=pairs.one"
    assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "does not exist"
  end

  test "a game that does not exist goes to the settings in the same language, without a page load",
       %{conn: conn} do
    assert {:error, {:live_redirect, %{to: "/de/memory"}}} = live(conn, "/de/memory/unknown")
  end

  # Else the Back button comes to the game that does not exist again
  test "the settings replace a game that does not exist in the history", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/memory/lobby")

    assert {:error, {:live_redirect, %{to: "/memory", kind: :replace}}} =
             live_redirect(view, to: ~p"/memory/unknown")
  end

  describe "the next games" do
    defp next_games(conn, path) do
      {:ok, view, _html} = live(conn, path)
      main = view |> element("#memory-main") |> render() |> LazyHTML.from_fragment()
      [json] = LazyHTML.attribute(main, "data-next-games")
      Jason.decode!(json)
    end

    test "tell which pages open without a page load", %{conn: conn} do
      games = next_games(conn, "/memory/#{create_game()}")

      assert %{"path" => "/set", "live" => true, "live_game" => false} = games["set"]
      assert %{"path" => "/memory", "live" => true, "live_game" => true} = games["memory"]
    end

    # The English pages are in a different live session
    test "without a translation open with a page load", %{conn: conn} do
      games = next_games(conn, "/pt/memory/#{create_game()}")

      assert %{"path" => "/pt/set", "live" => true} = games["set"]
      assert %{"path" => "/overlap", "live" => false} = games["overlap"]
    end
  end

  test "welcomes the people from the old site", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/memory/#{create_game()}?utm_source=pairs.one")

    assert has_element?(view, "#site-welcome")
  end

  describe "a notice" do
    setup %{conn: conn} do
      conn = get(conn, ~p"/memory/#{create_game()}")
      {:ok, view, _html} = live(conn)
      %{view: view, guest: {:guest, get_session(conn, "guest_id")}}
    end

    # The browser waits for a nested view before it shows the game
    test "shows without a nested view", %{view: view, guest: guest} do
      id = Notices.notify(guest, "The site restarts soon.")

      assert has_element?(view, "#notice-float #notice-#{id}")
      assert live_children(view) == []
    end

    test "leaves the game without a page load", %{view: view, guest: guest} do
      id =
        Notices.notify(guest, "Join me!",
          actions: [%{id: "join", label: "Join", href: "/memory"}]
        )

      assert {:error, {:live_redirect, %{to: "/memory"}}} =
               view |> element("#notice-#{id}-join") |> render_click()
    end

    test "goes to a game that is not a LiveView with a page load", %{view: view, guest: guest} do
      id =
        Notices.notify(guest, "Join me!",
          actions: [%{id: "join", label: "Join", href: "/set/abc"}]
        )

      assert {:error, {:redirect, %{to: "/set/abc"}}} =
               view |> element("#notice-#{id}-join") |> render_click()
    end
  end

  describe "the early socket of the game" do
    # The browser opens the socket at the tap (see game_socket.js)
    test "opens from the buttons and links that enter a Memory game", %{conn: conn} do
      open = create_game(2)
      {:ok, _, _} = Memory.join(open)

      {:ok, view, _html} = live(conn, ~p"/memory")
      assert has_element?(view, "#new-game[data-enter-game]")

      {:ok, view, _html} = live(conn, ~p"/memory/lobby")
      assert has_element?(view, "#join-#{open}[data-enter-game]")

      {:ok, view, _html} = live(conn, ~p"/")
      assert has_element?(view, "[phx-click=play_daily][data-enter-game]")
    end

    test "does not open from a game with a page load", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/set")

      assert has_element?(view, "#new-game")
      refute has_element?(view, "[data-enter-game]")
    end
  end

  describe "the head of a page" do
    defp user_token_meta(conn) do
      conn
      |> get(~p"/")
      |> html_response(200)
      |> LazyHTML.from_document()
      |> LazyHTML.query("head meta[name=user-token]")
      |> LazyHTML.attribute("content")
    end

    test "has the token of a signed-in user for the early socket", %{conn: conn} do
      %{conn: conn, user: user} = register_and_log_in_user(%{conn: conn})

      assert [token] = user_token_meta(conn)

      assert {:ok, socket} =
               Phoenix.ChannelTest.connect(OctomoctoWeb.UserSocket, %{"user_token" => token})

      assert socket.assigns.user_id == user.id
    end

    test "has no token for a guest", %{conn: conn} do
      assert user_token_meta(conn) == []
    end
  end

  describe "the entry without a page load" do
    for path <- ["/", "/memory/lobby", "/de", "/de/memory/lobby"] do
      test "from the Watch and Join links on #{path}", %{conn: conn} do
        started = create_game()
        {:ok, _, _} = Memory.join(started)
        open = create_game(2)
        {:ok, _, _} = Memory.join(open)

        {:ok, view, _html} = live(conn, unquote(path))
        prefix = if unquote(path) =~ "/de", do: "/de", else: ""

        assert has_element?(
                 view,
                 "#watch-#{started}[data-phx-link=redirect][href='#{prefix}/memory/#{started}?watch=1']"
               )

        assert has_element?(
                 view,
                 "#join-#{open}[data-phx-link=redirect][href='#{prefix}/memory/#{open}?from=lobby']"
               )
      end
    end
  end

  test "the settings and the lobby load the Elm code before the game, the front page does not",
       %{conn: conn} do
    for path <- ["/memory", "/memory/lobby", "/de/memory"] do
      {:ok, view, _html} = live(conn, path)
      assert has_element?(view, "#memory-prefetch[data-elm-src]")
    end

    {:ok, view, _html} = live(conn, "/")
    refute has_element?(view, "[data-elm-src]")
  end
end
