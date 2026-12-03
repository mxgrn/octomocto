defmodule OctomoctoWeb.NoIndexTest do
  use OctomoctoWeb.ConnCase, async: true

  test "tells search engines not to index a page on staging", %{conn: conn} do
    conn = get(%{conn | host: "staging.octomocto.com"}, ~p"/memory")

    assert get_resp_header(conn, "x-robots-tag") == ["noindex, nofollow"]
  end

  test "tells search engines not to index a static file on staging", %{conn: conn} do
    conn = get(%{conn | host: "staging.octomocto.com"}, "/robots.txt")

    assert get_resp_header(conn, "x-robots-tag") == ["noindex, nofollow"]
  end

  test "lets search engines index production", %{conn: conn} do
    conn = get(%{conn | host: "octomocto.com"}, ~p"/memory")

    assert get_resp_header(conn, "x-robots-tag") == []
  end
end
