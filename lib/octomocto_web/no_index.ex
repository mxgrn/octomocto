defmodule OctomoctoWeb.NoIndex do
  @moduledoc """
  Tells search engines not to index a host other than octomocto.com, such as
  staging.octomocto.com. Staging runs the same image as production, so
  without this header Google indexes its pages too.

  Do not block staging in robots.txt instead: Google does not crawl a blocked
  page, so it does not see this header and keeps the page in the index.

  Comes before `Plug.Static`, so that the static files get the header too.
  """
  @behaviour Plug

  import Plug.Conn

  @impl true
  def init(opts), do: opts

  @impl true
  def call(%Plug.Conn{host: "octomocto.com"} = conn, _opts), do: conn

  def call(conn, _opts), do: put_resp_header(conn, "x-robots-tag", "noindex, nofollow")
end
