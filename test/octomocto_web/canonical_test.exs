defmodule OctomoctoWeb.CanonicalTest do
  use OctomoctoWeb.ConnCase

  defp canonicals(conn, url) do
    html_response(get(conn, url), 200)
    |> LazyHTML.from_document()
    |> LazyHTML.query(~s(link[rel="canonical"]))
    |> LazyHTML.attribute("href")
  end

  test "each page of the sitemap is its own canonical page", %{conn: conn} do
    sitemap = response(get(conn, ~p"/sitemap.xml"), 200)
    urls = Regex.scan(~r{<loc>(.+?)</loc>}, sitemap, capture: :all_but_first) |> List.flatten()

    assert urls != []
    assert Enum.reject(urls, &(canonicals(conn, URI.parse(&1).path) == [&1])) == []
  end

  for path <- ["/privacy", "/terms", "/faq", "/de/faq"] do
    test "#{path} with a query has the canonical link of the page without it", %{conn: conn} do
      assert canonicals(conn, unquote(path) <> "?utm_source=x") ==
               [OctomoctoWeb.Endpoint.url() <> unquote(path)]
    end
  end
end
