defmodule OctomoctoWeb.HreflangTest do
  use OctomoctoWeb.ConnCase

  # A URL with a query or a tab URL has the canonical link of the page
  # without them, so only that page has the hreflang links

  defp hreflangs(conn, path) do
    html_response(get(conn, path), 200)
    |> LazyHTML.from_document()
    |> LazyHTML.query(~s(link[rel="alternate"][hreflang]))
    |> LazyHTML.attribute("hreflang")
  end

  for path <- [
        "/",
        "/pt",
        "/echo",
        "/memory",
        "/set",
        "/whack",
        "/de/whack",
        "/nimble-mosaic",
        "/sudoku",
        "/graze",
        "/faq"
      ] do
    test "#{path} has the hreflang links", %{conn: conn} do
      assert "x-default" in hreflangs(conn, unquote(path))
    end
  end

  # A Portuguese or Chinese browser of any region goes to /pt or /zh
  test "the hreflang links have no region or script", %{conn: conn} do
    hreflangs = hreflangs(conn, "/")

    assert "pt" in hreflangs
    assert "zh" in hreflangs
    refute "pt-BR" in hreflangs
    refute "zh-Hant" in hreflangs
  end

  for path <- [
        "/?tag=memory",
        "/echo?pads=2&players=1",
        "/echo/lobby",
        "/pt/echo?pads=2&players=1",
        "/memory?cards=16",
        "/memory/lobby",
        "/memory/campaign",
        "/set?players=1",
        "/set/lobby",
        "/whack?players=2",
        "/whack/lobby",
        "/nimble-mosaic?players=2",
        "/nimble-mosaic/lobby",
        "/sudoku?players=2",
        "/sudoku/lobby",
        "/graze?players=2",
        "/graze/lobby",
        "/faq?utm_source=x"
      ] do
    test "#{path} has no hreflang links", %{conn: conn} do
      assert hreflangs(conn, unquote(path)) == []
    end
  end
end
