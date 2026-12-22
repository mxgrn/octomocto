defmodule Octomocto.Traffic.Counter do
  @moduledoc """
  Counts the requests on this node, for the traffic page of the admins
  (/admin/traffic).

  The request process adds its request to a public ETS table, so a request
  does no database work. This process saves the counts to the database once a
  minute, and when it stops, so that a deploy loses no counts. It also deletes
  the counts that are too old.

  A bot can send a new user agent with each request. So the table has a limit
  for the number of different rows between two saves: requests over the limit
  are not counted, and the save writes their number in the log.
  """
  use GenServer

  require Logger

  alias Octomocto.Traffic

  @save_every_ms 60_000
  @max_rows 2_000
  # Limits for the size of one row, in bytes
  @max_user_agent 300
  @max_path 200

  def start_link(opts) do
    name = Keyword.get(opts, :name, __MODULE__)
    GenServer.start_link(__MODULE__, Keyword.put(opts, :name, name), name: name)
  end

  @impl true
  def init(opts) do
    # So that terminate/2 saves the last counts
    Process.flag(:trap_exit, true)
    table = opts[:name]
    :ets.new(table, [:set, :public, :named_table, write_concurrency: true])
    :ets.insert(table, {:max_rows, Keyword.get(opts, :max_rows, @max_rows)})

    save? = Keyword.get(opts, :save?, Application.get_env(:octomocto, :save_traffic, true))
    if save?, do: schedule_save()
    {:ok, %{table: table, save?: save?}}
  end

  defp schedule_save, do: Process.send_after(self(), :save, @save_every_ms)

  @impl true
  def handle_info(:save, state) do
    save(state.table)
    schedule_save()
    {:noreply, state}
  end

  def handle_info(_message, state), do: {:noreply, state}

  @impl true
  def terminate(_reason, %{save?: true, table: table}), do: save(table)
  def terminate(_reason, _state), do: :ok

  @doc "Counts one request with the client `ip` tuple and the `user_agent` (or nil)."
  def record(table \\ __MODULE__, ip, user_agent, path) do
    ip = ip |> :inet.ntoa() |> to_string()
    path = clean(path, @max_path)
    key = {Traffic.hour(DateTime.utc_now()), ip, clean(user_agent || "", @max_user_agent)}

    if :ets.member(table, key) or :ets.info(table, :size) <= max_rows(table) do
      :ets.update_counter(table, key, {2, 1}, {key, 0, path})
      :ets.update_element(table, key, {3, path})
    else
      :ets.update_counter(table, :not_counted, {2, 1}, {:not_counted, 0})
    end

    :ok
  rescue
    # No table while this process restarts. The count must not break the request.
    ArgumentError -> :ok
  end

  defp max_rows(table), do: :ets.lookup_element(table, :max_rows, 2)

  # Postgres does not save invalid UTF-8 or null bytes, and one such text would
  # stop the save of all rows. The copy lets go of the full request data.
  defp clean(text, max) do
    text
    |> binary_part(0, min(byte_size(text), max))
    |> String.replace_invalid("")
    |> String.replace("\0", "")
    |> :binary.copy()
  end

  @doc """
  Moves the counts from the `table` to the database, and deletes the old
  counts there. If the database is not available, the counts stay in the
  table for the next save.
  """
  def save(table \\ __MODULE__) do
    log_not_counted(table)
    rows = take_rows(table)

    try do
      if rows != [], do: Traffic.add_counts(rows)
      Traffic.delete_old()
      :ok
    rescue
      error in DBConnection.ConnectionError ->
        put_back(table, rows)
        Logger.warning("Traffic counts not saved: #{Exception.message(error)}")

      error in Postgrex.Error ->
        # The same rows would fail again, so they do not go back
        Logger.error("Traffic counts lost: #{Exception.message(error)}")
    end
  end

  # Takes each row in one step, so that no request between is lost
  defp take_rows(table) do
    for key <-
          :ets.select(table, [{{{:"$1", :"$2", :"$3"}, :_, :_}, [], [{{:"$1", :"$2", :"$3"}}]}]),
        {{hour, ip, user_agent}, count, path} <- :ets.take(table, key) do
      %{hour: hour, ip: ip, user_agent: user_agent, last_path: path, count: count}
    end
  end

  defp put_back(table, rows) do
    for row <- rows do
      key = {row.hour, row.ip, row.user_agent}
      :ets.update_counter(table, key, {2, row.count}, {key, 0, row.last_path})
    end
  end

  defp log_not_counted(table) do
    for {:not_counted, count} <- :ets.take(table, :not_counted) do
      Logger.warning("#{count} requests not counted for the traffic page: too many clients")
    end
  end
end
