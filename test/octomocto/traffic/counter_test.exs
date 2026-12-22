defmodule Octomocto.Traffic.CounterTest do
  use Octomocto.DataCase, async: true

  import ExUnit.CaptureLog

  alias Octomocto.Traffic.{Counter, HourlyCount}

  @table :traffic_counter_test

  defp start_counter(opts \\ []),
    do: start_supervised!({Counter, Keyword.merge([name: @table, save?: false], opts)})

  test "saves the counts since the last save" do
    start_counter()

    for _ <- 1..3, do: Counter.record(@table, {192, 0, 2, 1}, "bot", "/")
    Counter.record(@table, {192, 0, 2, 1}, nil, "/pt/memory")
    Counter.save(@table)
    Counter.record(@table, {192, 0, 2, 1}, "bot", "/")
    Counter.save(@table)

    rows = Repo.all(HourlyCount)
    # Two rows, or more when the hour changes during the test
    assert rows |> Enum.filter(&(&1.user_agent == "bot")) |> Enum.sum_by(& &1.count) == 4

    assert [%{ip: "192.0.2.1", count: 1, last_path: "/pt/memory"}] =
             Enum.filter(rows, &(&1.user_agent == ""))
  end

  test "saves the counts when it stops" do
    pid = start_counter(save?: true)
    Ecto.Adapters.SQL.Sandbox.allow(Repo, self(), pid)

    Counter.record(@table, {192, 0, 2, 1}, "bot", "/")
    stop_supervised!(Counter)

    assert [%{count: 1}] = Repo.all(HourlyCount)
  end

  test "does not count more different clients than the limit" do
    start_counter(max_rows: 2)

    for n <- 1..4, do: Counter.record(@table, {192, 0, 2, 1}, "bot #{n}", "/")
    # A client that is in the table still counts
    Counter.record(@table, {192, 0, 2, 1}, "bot 1", "/")

    assert capture_log(fn -> Counter.save(@table) end) =~ "2 requests"

    assert [%{user_agent: "bot 1", count: 2}, %{user_agent: "bot 2", count: 1}] =
             HourlyCount |> order_by(:user_agent) |> Repo.all()
  end

  test "keeps text that Postgres can save" do
    start_counter()

    Counter.record(@table, {192, 0, 2, 1}, "bot\xFF\0" <> String.duplicate("é", 300), "/\xFF")
    Counter.save(@table)

    assert [%{user_agent: "bot" <> _ = user_agent, last_path: "/"}] = Repo.all(HourlyCount)
    assert String.valid?(user_agent)
    assert byte_size(user_agent) <= 300
  end

  test "does not fail a request when the counter is down" do
    assert Counter.record(:no_such_counter, {192, 0, 2, 1}, "bot", "/") == :ok
  end
end
