defmodule OctomoctoWeb.DonatePageTest do
  use OctomoctoWeb.ConnCase

  test "the donate page links to Patreon", %{conn: conn} do
    document = LazyHTML.from_document(html_response(get(conn, ~p"/donate"), 200))

    assert LazyHTML.query(document, "#donate-patreon") |> LazyHTML.attribute("href") == [
             "https://patreon.com/mxgrn"
           ]
  end

  test "the donate page has the language of its prefix", %{conn: conn} do
    document = LazyHTML.from_document(html_response(get(conn, ~p"/de/donate"), 200))

    assert LazyHTML.query(document, "#donate-patreon") |> LazyHTML.text() =~
             "Auf Patreon unterstützen"
  end

  test "the donate page tells search engines its URL and its translations", %{conn: conn} do
    document = LazyHTML.from_document(html_response(get(conn, ~p"/de/donate"), 200))
    base = OctomoctoWeb.Endpoint.url()

    assert LazyHTML.query(document, "link[rel=canonical]") |> LazyHTML.attribute("href") ==
             [base <> "/de/donate"]

    assert LazyHTML.query(document, "link[hreflang=de]") |> LazyHTML.attribute("href") ==
             [base <> "/de/donate"]

    assert LazyHTML.query(document, "link[hreflang=en]") |> LazyHTML.attribute("href") ==
             [base <> "/donate"]
  end

  test "a donate URL with a query has only the canonical link", %{conn: conn} do
    document = LazyHTML.from_document(html_response(get(conn, ~p"/donate?ref=x"), 200))

    assert LazyHTML.query(document, "link[rel=canonical]") |> LazyHTML.attribute("href") ==
             [OctomoctoWeb.Endpoint.url() <> "/donate"]

    assert LazyHTML.query(document, "link[hreflang]") |> Enum.empty?()
  end

  test "the footer links to the donate page in the language of the page", %{conn: conn} do
    english = LazyHTML.from_document(html_response(get(conn, ~p"/"), 200))
    german = LazyHTML.from_document(html_response(get(conn, ~p"/de/memory"), 200))

    assert LazyHTML.query(english, "#donate-link") |> LazyHTML.attribute("href") == ["/donate"]
    assert LazyHTML.query(german, "#donate-link") |> LazyHTML.attribute("href") == ["/de/donate"]
  end
end
