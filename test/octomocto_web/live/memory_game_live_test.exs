defmodule OctomoctoWeb.MemoryGameLiveTest do
  use OctomoctoWeb.ConnCase

  import Phoenix.LiveViewTest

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

  test "a game that does not exist goes to the settings in the same language", %{conn: conn} do
    assert {:error, {:redirect, %{to: "/de/memory"}}} = live(conn, "/de/memory/unknown")
  end

  test "welcomes the people from the old site", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/memory/#{create_game()}?utm_source=pairs.one")

    assert has_element?(view, "#site-welcome")
  end

  test "shows each notice one time, in the view of the game notices", %{conn: conn} do
    conn = get(conn, ~p"/memory/#{create_game()}")
    {:ok, view, _html} = live(conn)

    id = Notices.notify({:guest, get_session(conn, "guest_id")}, "The site restarts soon.")

    assert view |> find_live_child("game-notices-live") |> has_element?("#notice-#{id}")
    refute has_element?(view, "#notice-float")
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
