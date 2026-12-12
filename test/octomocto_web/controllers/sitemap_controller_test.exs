defmodule OctomoctoWeb.SitemapControllerTest do
  use OctomoctoWeb.ConnCase, async: true

  test "GET /sitemap.xml does not list the archived Station Escape", %{conn: conn} do
    body = conn |> get(~p"/sitemap.xml") |> response(200)

    refute body =~ "/astronaut"
  end

  test "GET /sitemap.xml lists the FAQ and donate pages in each language", %{conn: conn} do
    body = conn |> get(~p"/sitemap.xml") |> response(200)

    for page <- ["/faq", "/donate"],
        path <- [page | Enum.map(OctomoctoWeb.Locale.other_locales(), &"/#{&1}#{page}")] do
      assert body =~ "<loc>#{OctomoctoWeb.Endpoint.url()}#{path}</loc>"
    end
  end
end
