defmodule Octomocto.Traffic do
  @moduledoc """
  The requests of the last 7 days, for the traffic page of the admins
  (/admin/traffic). The database has one row for each hour, IP and user agent
  (see `Octomocto.Traffic.HourlyCount`). `Octomocto.Traffic.Counter` of each
  node adds its counts to these rows once a minute.

  The periods are `:day` (the last 24 hours) and `:week` (the last 7 days).
  The current hour is one of these hours.
  """
  import Ecto.Query

  alias Octomocto.Repo
  alias Octomocto.Traffic.HourlyCount

  @hours %{day: 24, week: 7 * 24}
  # The user agents that each group of the page shows
  @user_agents 10
  # Postgres has a limit of 65,535 parameters for one query
  @insert_rows 5_000

  # The name that a bot gives in its user agent, or null: a name that ends with
  # "bot", "crawler" or "spider", followed by its version: "Amazonbot/0.1". The
  # version is required, so that a phone like "CUBOT X30" and a link like
  # "/support/amazonbot)" are not bot names.
  defmacrop bot_name(user_agent) do
    quote do
      fragment(
        "substring(? from '(\\?i)([a-z0-9_.-]*(\\?:bot|crawler|spider))/')",
        unquote(user_agent)
      )
    end
  end

  @doc "Gives the start of the hour of the time `at`."
  def hour(at), do: %{at | minute: 0, second: 0, microsecond: {0, 0}}

  # The first hour of the period
  defp since(period, now), do: now |> hour() |> DateTime.add(1 - @hours[period], :hour)

  @doc "Adds the counts in `rows` to the counts in the database."
  def add_counts(rows) do
    # All nodes write the rows in the same order, so that two saves at the
    # same time cannot lock each other
    rows
    |> Enum.sort_by(&{DateTime.to_unix(&1.hour), &1.ip, &1.user_agent})
    |> Enum.chunk_every(@insert_rows)
    |> Enum.each(fn rows ->
      Repo.insert_all(HourlyCount, rows,
        conflict_target: [:hour, :ip, :user_agent],
        on_conflict:
          from(c in HourlyCount,
            update: [
              set: [
                count: fragment("? + EXCLUDED.count", c.count),
                last_path: fragment("EXCLUDED.last_path")
              ]
            ]
          )
      )
    end)
  end

  @doc "Deletes the counts from before the last 7 days."
  def delete_old(now \\ DateTime.utc_now()) do
    since = since(:week, now)
    Repo.delete_all(from c in HourlyCount, where: c.hour < ^since)
  end

  @doc "Gives the number of requests in the period, and the first hour that has some (or nil)."
  def summary(period, now \\ DateTime.utc_now()) do
    since = since(period, now)

    Repo.one(
      from c in HourlyCount,
        where: c.hour >= ^since,
        select: %{count: coalesce(sum(c.count), 0), first_hour: min(c.hour)}
    )
  end

  @doc """
  Gives the IPs with the most requests in the period first. Each has its top
  user agents, `[{user_agent or nil, count}]`, and the number of all its user
  agents.
  """
  def top_ips(period, limit, now \\ DateTime.utc_now()) do
    since = since(period, now)

    counts =
      from c in HourlyCount,
        where: c.hour >= ^since,
        select: %{
          key: c.ip,
          ip: c.ip,
          user_agent: c.user_agent,
          bot: bot_name(c.user_agent),
          count: c.count
        }

    groups = top_groups(counts, limit)
    ips = Enum.map(groups, & &1.key)

    last =
      from(c in HourlyCount,
        where: c.hour >= ^since and c.ip in ^ips,
        distinct: c.ip,
        order_by: [c.ip, desc: c.hour],
        select: {c.ip, %{last_hour: c.hour, last_path: c.last_path}}
      )
      |> Repo.all()
      |> Map.new()

    for group <- groups, do: group |> Map.put(:ip, group.key) |> Map.merge(last[group.key])
  end

  @doc """
  Groups the requests in the period by user agent, the most requests first. A
  bot is grouped by its name, so that its versions are together. Other user
  agents are grouped by the full text.
  """
  def top_user_agents(period, limit, now \\ DateTime.utc_now()) do
    since = since(period, now)

    counts =
      from c in HourlyCount,
        where: c.hour >= ^since,
        select: %{
          key:
            fragment(
              "coalesce('bot:' || lower(?), 'full:' || ?)",
              bot_name(c.user_agent),
              c.user_agent
            ),
          ip: c.ip,
          user_agent: c.user_agent,
          bot: bot_name(c.user_agent),
          count: c.count
        }

    for group <- top_groups(counts, limit) do
      {user_agent, _count} = hd(group.user_agents)
      Map.merge(group, %{name: group.bot || user_agent, bot?: group.bot != nil})
    end
  end

  # Adds the `counts` with the same key, and gives the groups with the most
  # requests. The `bot` of a group is the bot name in its top user agent.
  defp top_groups(counts, limit) do
    groups =
      Repo.all(
        from c in subquery(counts),
          group_by: c.key,
          order_by: [desc: sum(c.count), asc: c.key],
          limit: ^limit,
          select: %{key: c.key, count: sum(c.count), ip_count: count(c.ip, :distinct)}
      )

    keys = Enum.map(groups, & &1.key)

    user_agents =
      from c in subquery(counts),
        where: c.key in ^keys,
        group_by: [c.key, c.user_agent, c.bot],
        windows: [
          by_count: [partition_by: c.key, order_by: [desc: sum(c.count), asc: c.user_agent]],
          all: [partition_by: c.key]
        ],
        select: %{
          key: c.key,
          user_agent: c.user_agent,
          bot: c.bot,
          count: sum(c.count),
          place: over(row_number(), :by_count),
          total: over(count(), :all)
        }

    rows =
      from(u in subquery(user_agents), where: u.place <= @user_agents, order_by: u.place)
      |> Repo.all()
      |> Enum.group_by(& &1.key)

    for group <- groups do
      [top | _] = rows = rows[group.key]

      Map.merge(group, %{
        bot: top.bot,
        user_agent_count: top.total,
        user_agents: Enum.map(rows, &{if(&1.user_agent != "", do: &1.user_agent), &1.count})
      })
    end
  end
end
