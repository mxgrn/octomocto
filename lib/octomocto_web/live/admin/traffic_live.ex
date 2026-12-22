defmodule OctomoctoWeb.Admin.TrafficLive do
  @moduledoc """
  The requests of the last 24 hours or the last 7 days on all nodes (see
  `Octomocto.Traffic`), grouped by IP or by user agent, the most requests
  first, with buttons that add them to the blocklist. Only the top 10 rows.
  """
  use OctomoctoWeb, :live_view

  alias Octomocto.{Blocklist, Traffic}

  @note "From the traffic page"
  @rows 10

  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(page_title: "Traffic", noindex: true)
     |> stream_configure(:ips, dom_id: &row_id(&1.ip))
     |> stream_configure(:user_agents, dom_id: &user_agent_row_id(&1.name))}
  end

  def handle_params(params, _uri, socket) do
    by = if params["by"] == "user_agent", do: :user_agent, else: :ip
    period = if params["period"] == "week", do: :week, else: :day
    {:noreply, socket |> assign(by: by, period: period) |> load()}
  end

  defp load(socket) do
    period = socket.assigns.period

    socket =
      case socket.assigns.by do
        :ip ->
          ips = period |> Traffic.top_ips(@rows) |> Enum.map(&with_blocks/1)
          stream(socket, :ips, ips, reset: true)

        :user_agent ->
          user_agents =
            period
            |> Traffic.top_user_agents(@rows)
            |> Enum.map(&Map.put(&1, :blocked?, Blocklist.user_agent_blocked?(&1.name)))

          stream(socket, :user_agents, user_agents, reset: true)
      end

    assign(socket, summary: Traffic.summary(period), loaded_at: DateTime.utc_now())
  end

  # The address of the page. The defaults are not in the address.
  defp traffic_path(by, period) do
    params =
      if(by == :user_agent, do: [by: "user_agent"], else: []) ++
        if(period == :week, do: [period: "week"], else: [])

    ~p"/admin/traffic?#{params}"
  end

  # Adds if the IP is blocked for all user agents, and for each user agent
  defp with_blocks(row) do
    {:ok, ip} = row.ip |> String.to_charlist() |> :inet.parse_address()

    user_agents =
      Enum.map(row.user_agents, fn {user_agent, count} ->
        %{user_agent: user_agent, count: count, blocked?: Blocklist.blocked?(ip, user_agent)}
      end)

    %{row | user_agents: user_agents} |> Map.put(:blocked?, Blocklist.blocked?(ip, nil))
  end

  @doc "Gives the DOM id of the row of the `ip` text."
  def row_id(ip), do: "ip-" <> (ip |> String.replace(".", "_") |> String.replace(":", "-"))

  @doc "Gives the DOM id of the row of a user agent group, by its `name`."
  def user_agent_row_id(name), do: "ua-#{:erlang.phash2(name)}"

  def handle_event("refresh", _params, socket), do: {:noreply, load(socket)}

  def handle_event("block", params, socket) do
    attrs = %{ip: params["ip"], user_agent: params["user_agent"], note: @note}

    socket =
      case Blocklist.create_entry(attrs) do
        {:ok, _entry} ->
          put_flash(socket, :info, "Blocked #{blocked_text(attrs)}")

        {:error, changeset} ->
          {field, {message, _}} = hd(changeset.errors)
          put_flash(socket, :error, "Not blocked: #{field} #{message}")
      end

    # The cache of this node gets the entry through the PubSub
    _ = :sys.get_state(Blocklist.Cache)
    {:noreply, load(socket)}
  end

  defp blocked_text(%{ip: ip, user_agent: nil}), do: ip
  defp blocked_text(%{ip: nil, user_agent: user_agent}), do: "#{user_agent} from any IP"
  defp blocked_text(%{ip: ip, user_agent: user_agent}), do: "#{ip} with #{user_agent}"

  def render(assigns) do
    ~H"""
    <Layouts.app
      flash={@flash}
      current_scope={@current_scope}
      games_played={@games_played}
      online_count={@online_count}
    >
      <div id="admin-traffic" class="flex flex-col gap-6 pt-2 pb-4">
        <div class="flex flex-wrap items-end justify-between gap-4">
          <div>
            <.link
              id="admin-link"
              navigate={~p"/admin"}
              class="inline-flex items-center gap-1 text-sm text-base-content/60 transition hover:text-base-content"
            >
              <.icon name="hero-chevron-left-micro" class="size-4" /> Admin
            </.link>
            <h1 class="text-2xl font-semibold tracking-tight text-octo-navy dark:text-base-content">
              Traffic
            </h1>
            <p id="traffic-summary" class="mt-1 text-sm text-base-content/60">
              <span class="font-semibold text-base-content/80">{@summary.count} requests</span>
              {if @summary.first_hour, do: "since #{hour_text(@summary.first_hour)} UTC"}. Loaded at {Calendar.strftime(
                @loaded_at,
                "%H:%M:%S"
              )} UTC. New requests show after one minute at most. Static files are not included.
            </p>
          </div>
          <div class="flex items-center gap-2">
            <.link
              id="blocklist-link"
              navigate={~p"/admin/blocklist"}
              class="inline-flex items-center gap-1.5 rounded-full px-4 py-2 text-sm font-semibold text-octo-indigo ring-1 ring-octo-indigo/30 transition hover:bg-octo-indigo/5 dark:text-octo-indigo-light"
            >
              <.icon name="hero-no-symbol-micro" class="size-4" /> Blocklist
            </.link>
            <button
              id="refresh"
              type="button"
              phx-click="refresh"
              class="inline-flex items-center gap-1.5 rounded-full bg-octo-indigo px-4 py-2 text-sm font-semibold text-white shadow-sm transition hover:shadow-md hover:shadow-octo-indigo/20 active:scale-95"
            >
              <.icon name="hero-arrow-path-micro" class="size-4 phx-click-loading:animate-spin" />
              Refresh
            </button>
          </div>
        </div>

        <div class="flex flex-wrap items-center justify-between gap-3">
          <.tabs
            id="traffic-tabs"
            tabs={[
              {"tab-ip", "By IP", traffic_path(:ip, @period), @by == :ip},
              {"tab-user-agent", "By user agent", traffic_path(:user_agent, @period),
               @by == :user_agent}
            ]}
          />
          <.tabs
            id="traffic-periods"
            tabs={[
              {"period-day", "24 hours", traffic_path(@by, :day), @period == :day},
              {"period-week", "7 days", traffic_path(@by, :week), @period == :week}
            ]}
          />
        </div>

        <ul :if={@by == :ip} id="ips" phx-update="stream" class="flex flex-col gap-3">
          <li
            id="ips-empty"
            class="hidden only:block rounded-2xl border border-dashed border-base-content/20 p-8 text-center text-sm text-base-content/60"
          >
            No requests yet
          </li>
          <li
            :for={{id, row} <- @streams.ips}
            id={id}
            class={[
              "flex flex-col gap-3 rounded-2xl bg-white p-4 shadow-sm ring-1 ring-base-content/10 transition dark:bg-base-100",
              row.blocked? && "opacity-60"
            ]}
          >
            <div class="flex flex-wrap items-center gap-x-3 gap-y-2">
              <.count count={row.count} />
              <span class="font-mono text-sm font-medium text-octo-navy dark:text-base-content">
                {row.ip}
              </span>
              <.blocked_badge :if={row.blocked?} />
              <span class="min-w-0 flex-1 truncate text-xs text-base-content/50">
                Last: {hour_text(row.last_hour)} {row.last_path}
              </span>
              <button
                :if={!row.blocked?}
                type="button"
                data-role="block-ip"
                phx-click="block"
                phx-value-ip={row.ip}
                data-confirm={"Block #{row.ip} for all user agents?"}
                class="inline-flex items-center gap-1 rounded-full px-3 py-1 text-xs font-semibold text-error ring-1 ring-error/30 transition hover:bg-error/10"
              >
                <.icon name="hero-no-symbol-micro" class="size-3.5" /> Block IP
              </button>
            </div>
            <ul class="flex flex-col gap-1.5 border-t border-base-content/5 pt-3">
              <li :for={ua <- row.user_agents} class="flex items-start gap-3 text-xs">
                <span class="w-10 shrink-0 text-right tabular-nums text-base-content/60">
                  {ua.count}
                </span>
                <.user_agent user_agent={ua.user_agent} />
                <span
                  :if={ua.blocked? && !row.blocked?}
                  class="shrink-0 rounded-full bg-error/10 px-2 py-0.5 font-semibold text-error"
                >
                  Blocked
                </span>
                <div
                  :if={ua.user_agent && !ua.blocked?}
                  class="flex shrink-0 flex-col items-end gap-1 sm:flex-row sm:items-center"
                >
                  <button
                    type="button"
                    data-role="block-ip-user-agent"
                    phx-click="block"
                    phx-value-ip={row.ip}
                    phx-value-user_agent={ua.user_agent}
                    data-confirm={"Block #{row.ip} only with this user agent?"}
                    class="rounded-full px-2 py-0.5 font-semibold text-error/80 transition hover:bg-error/10 hover:text-error"
                  >
                    Block IP + user agent
                  </button>
                  <.prefill_link user_agent={ua.user_agent} />
                </div>
              </li>
              <.more_user_agents count={row.user_agent_count - length(row.user_agents)} />
            </ul>
          </li>
        </ul>

        <ul
          :if={@by == :user_agent}
          id="user-agents"
          phx-update="stream"
          class="flex flex-col gap-3"
        >
          <li
            id="user-agents-empty"
            class="hidden only:block rounded-2xl border border-dashed border-base-content/20 p-8 text-center text-sm text-base-content/60"
          >
            No requests yet
          </li>
          <li
            :for={{id, group} <- @streams.user_agents}
            id={id}
            class={[
              "flex flex-col gap-3 rounded-2xl bg-white p-4 shadow-sm ring-1 ring-base-content/10 transition dark:bg-base-100",
              group.blocked? && "opacity-60"
            ]}
          >
            <div class="flex flex-wrap items-center gap-x-3 gap-y-2">
              <.count count={group.count} />
              <span
                :if={group.bot?}
                class="font-mono text-sm font-semibold text-octo-navy dark:text-base-content"
              >
                {group.name}
              </span>
              <span
                :if={!group.bot?}
                class="rounded-full bg-base-content/5 px-2 py-0.5 text-xs font-medium text-base-content/60"
              >
                {if group.name, do: "Full user agent", else: "No user agent"}
              </span>
              <span data-role="ip-count" class="text-xs text-base-content/50">
                {group.ip_count} {if group.ip_count == 1, do: "IP", else: "IPs"}
              </span>
              <.blocked_badge :if={group.blocked?} />
              <span class="flex-1"></span>
              <button
                :if={group.bot? && !group.blocked?}
                type="button"
                data-role="block-bot"
                phx-click="block"
                phx-value-user_agent={group.name}
                data-confirm={"Block #{group.name} from any IP?"}
                class="inline-flex items-center gap-1 rounded-full px-3 py-1 text-xs font-semibold text-error ring-1 ring-error/30 transition hover:bg-error/10"
              >
                <.icon name="hero-no-symbol-micro" class="size-3.5" /> Block {group.name}
              </button>
              <.prefill_link
                :if={!group.bot? && group.name && !group.blocked?}
                user_agent={group.name}
              />
            </div>
            <ul class="flex flex-col gap-1.5 border-t border-base-content/5 pt-3">
              <li
                :for={{user_agent, count} <- group.user_agents}
                class="flex items-start gap-3 text-xs"
              >
                <span class="w-10 shrink-0 text-right tabular-nums text-base-content/60">
                  {count}
                </span>
                <.user_agent user_agent={user_agent} />
              </li>
              <.more_user_agents count={group.user_agent_count - length(group.user_agents)} />
            </ul>
          </li>
        </ul>
      </div>
    </Layouts.app>
    """
  end

  defp hour_text(hour), do: Calendar.strftime(hour, "%b %-d, %H:00")

  attr :id, :string, required: true
  attr :tabs, :list, required: true, doc: "one `{id, label, path, active?}` for each tab"

  defp tabs(assigns) do
    ~H"""
    <nav
      id={@id}
      class="inline-flex w-fit gap-1 rounded-full bg-base-content/5 p-1 text-sm font-semibold"
    >
      <.link
        :for={{id, label, path, active?} <- @tabs}
        id={id}
        patch={path}
        class={[
          "rounded-full px-4 py-1.5 transition",
          if(active?,
            do: "bg-white text-octo-navy shadow-sm dark:bg-base-100 dark:text-base-content",
            else: "text-base-content/60 hover:text-base-content"
          )
        ]}
      >
        {label}
      </.link>
    </nav>
    """
  end

  attr :count, :integer, required: true

  defp more_user_agents(assigns) do
    ~H"""
    <li :if={@count > 0} class="pl-13 text-xs text-base-content/50">
      and {@count} more {if @count == 1, do: "user agent", else: "user agents"}
    </li>
    """
  end

  attr :count, :integer, required: true

  defp count(assigns) do
    ~H"""
    <span
      data-role="count"
      class="min-w-12 rounded-lg bg-octo-indigo/10 px-2 py-1 text-center font-semibold tabular-nums text-octo-indigo dark:bg-octo-indigo-light/15 dark:text-octo-indigo-light"
    >
      {@count}
    </span>
    """
  end

  defp blocked_badge(assigns) do
    ~H"""
    <span
      data-role="blocked"
      class="rounded-full bg-error/10 px-2 py-0.5 text-xs font-semibold text-error"
    >
      Blocked
    </span>
    """
  end

  attr :user_agent, :string

  defp user_agent(assigns) do
    ~H"""
    <span class={[
      "min-w-0 flex-1 break-all font-mono",
      if(@user_agent, do: "text-base-content/80", else: "italic text-base-content/50")
    ]}>
      {@user_agent || "No user agent"}
    </span>
    """
  end

  attr :user_agent, :string, required: true

  # Opens the blocklist form with the full user agent, to cut it before blocking
  defp prefill_link(assigns) do
    ~H"""
    <.link
      data-role="block-user-agent"
      navigate={~p"/admin/blocklist?#{[user_agent: @user_agent]}"}
      title="Opens the blocklist form, to block it from any IP"
      class="shrink-0 rounded-full px-2 py-0.5 text-xs font-semibold text-error/80 transition hover:bg-error/10 hover:text-error"
    >
      Block user agent…
    </.link>
    """
  end
end
