defmodule Octomocto.Whack.Game do
  @moduledoc """
  One game of Whack (alpha): moles come up from the holes of one shared
  board for `@duration_ms`. All players see the same moles. The first
  player who whacks a mole gets its point, and the mole goes down for all.
  Some moles are bombs: a whacked bomb takes `@bomb_penalty` points. A tap
  on an empty hole takes `@miss_penalty` point. The highest score wins.

  The game process ticks every `@tick_ms` while the field runs. The tick
  brings new moles up, more and more often, and takes the old moles away.
  Each such change is only broadcast (see `Octomocto.RaceServer`). A
  whack changes the scores, so it is published.

  The players see a mole a bit later than the server brings it up, because
  of the network delay. Thus a mole can be whacked until `@lag_ms` after
  it went down. A tap on a hole whose mole another player whacked less
  than `@lag_ms` ago counts for nothing.

  The players, the clock, the lists of the settings page and the copy in
  `Octomocto.Whack.Store` are the same as in the other games, see
  `Octomocto.RaceServer`. Each change is broadcast on the
  `"whack_game:<id>"` PubSub topic as `{:whack_state, state}`.
  """
  use Octomocto.RaceServer,
    topic: "whack_game",
    state_message: :whack_state,
    lobby_topic: "whack_lobby",
    store: Octomocto.Whack.Store,
    context: Octomocto.Whack

  alias Octomocto.RaceServer

  @holes 9
  @duration_ms 60_000
  @tick_ms 50
  # Before the start, the tick only waits for the countdown
  @idle_tick_ms 250
  @lag_ms 250
  # A whacked mole stays in the state for this time, so that all players
  # see who whacked it
  @whacked_ms 500
  @bomb_chance 0.2
  @mole_points 1
  @bomb_penalty 3
  @miss_penalty 1
  # The first mole comes up after this time
  @first_mole_ms 500

  @impl true
  def init_settings(_config), do: %{}

  @impl true
  def new_field(state) do
    schedule_tick(state.field_id, @idle_tick_ms)
    Map.merge(state, %{moles: [], next_mole_id: 1, next_mole_at: nil})
  end

  @impl true
  def new_player(player), do: Map.merge(player, counts())

  @impl true
  def reset_player(player), do: Map.merge(player, counts())

  defp counts, do: %{hits: 0, misses: 0, bombs: 0}

  # The game starts again on another node: its ticks were on the old node
  @impl true
  def restore(state) do
    schedule_tick(state.field_id, @tick_ms)
    state
  end

  @impl true
  def handle_move({:whack, player_id, hole}, state)
      when is_map_key(state.players, player_id) and is_integer(hole) and hole >= 0 and
             hole < @holes do
    now = RaceServer.now()

    if running?(state, now) do
      whack(state, player_id, hole, now)
    else
      {:ignore, :ok, state}
    end
  end

  def handle_move(_move, state), do: {:ignore, :ok, state}

  defp whack(state, player_id, hole, now) do
    case Enum.find(state.moles, &(&1.hole == hole and up?(&1, now - @lag_ms))) do
      nil ->
        if Enum.any?(state.moles, &(&1.hole == hole and whacked_since?(&1, now - @lag_ms))) do
          # Another player was faster
          {:ignore, :ok, state}
        else
          state = update_player(state, player_id, -@miss_penalty, :misses)
          {:publish, :ok, state}
        end

      mole ->
        {points, count} =
          if mole.kind == :bomb, do: {-@bomb_penalty, :bombs}, else: {@mole_points, :hits}

        moles =
          Enum.map(state.moles, fn m ->
            if m.id == mole.id, do: %{m | hit_by: player_id, hit_at: now}, else: m
          end)

        state = %{state | moles: moles} |> update_player(player_id, points, count)
        {:publish, :ok, state}
    end
  end

  defp update_player(state, player_id, points, count) do
    update_in(state.players[player_id], fn p ->
      p |> Map.update!(:score, &(&1 + points)) |> Map.update!(count, &(&1 + 1))
    end)
  end

  # The mole is up and nobody whacked it at the time `t`
  defp up?(mole, t), do: mole.hit_by == nil and mole.until >= t

  defp whacked_since?(mole, t), do: mole.hit_by != nil and mole.hit_at >= t

  @impl true
  def handle_message({:whack_tick, field_id}, %{field_id: field_id} = state) do
    now = RaceServer.now()

    cond do
      state.finished_at != nil ->
        {:ignore, state}

      state.started_at == nil or now < state.started_at ->
        schedule_tick(field_id, if(state.started_at, do: @tick_ms, else: @idle_tick_ms))
        {:ignore, state}

      now >= end_at(state) ->
        {:publish, %{state | moles: [], finished_at: end_at(state)}}

      true ->
        schedule_tick(field_id, @tick_ms)
        tick(state, now)
    end
  end

  # A tick of an older field
  def handle_message(_message, state), do: {:ignore, state}

  defp schedule_tick(field_id, ms), do: Process.send_after(self(), {:whack_tick, field_id}, ms)

  defp end_at(state), do: state.started_at + @duration_ms

  defp running?(state, now),
    do:
      state.started_at != nil and now >= state.started_at and now < end_at(state) and
        state.finished_at == nil

  # Takes the old moles away, and brings the new ones up
  defp tick(state, now) do
    state = %{state | next_mole_at: state.next_mole_at || state.started_at + @first_mole_ms}
    kept = Enum.reject(state.moles, &gone?(&1, now))
    removed = length(kept) != length(state.moles)
    {state, added} = add_moles(%{state | moles: kept}, now, false)

    if added or removed, do: {:broadcast, state}, else: {:ignore, state}
  end

  defp gone?(mole, now) do
    if mole.hit_by,
      do: mole.hit_at + @whacked_ms < now,
      else: mole.until + @lag_ms < now
  end

  defp add_moles(state, now, added) do
    if state.next_mole_at <= now do
      progress = (now - state.started_at) / @duration_ms
      free = Enum.to_list(0..(@holes - 1)) -- Enum.map(state.moles, & &1.hole)

      state =
        case free do
          [] ->
            state

          holes ->
            mole = %{
              id: state.next_mole_id,
              hole: Enum.random(holes),
              kind: if(:rand.uniform() < @bomb_chance, do: :bomb, else: :mole),
              from: now,
              until: now + round(lerp(1300, 750, progress)),
              hit_by: nil,
              hit_at: nil
            }

            %{state | moles: state.moles ++ [mole], next_mole_id: state.next_mole_id + 1}
        end

      interval = lerp(850, 380, progress) / (1 + 0.35 * (map_size(state.players) - 1))
      jitter = 0.75 + :rand.uniform() * 0.5
      state = %{state | next_mole_at: state.next_mole_at + round(interval * jitter)}
      add_moles(state, now, added or free != [])
    else
      {state, added}
    end
  end

  defp lerp(from, to, progress), do: from + (to - from) * min(max(progress, 0), 1)

  @impl true
  def lobby_settings(_state), do: %{}

  @impl true
  def result_settings(_state), do: %{}

  @impl true
  def public_field(state) do
    %{
      now: RaceServer.now(),
      duration_ms: @duration_ms,
      holes: @holes,
      lag_ms: @lag_ms,
      moles:
        Enum.map(state.moles, fn mole ->
          Map.take(mole, [:id, :hole, :kind, :from, :until, :hit_by])
        end),
      counts:
        for {id, p} <- state.players do
          %{id: id, hits: p.hits, misses: p.misses, bombs: p.bombs}
        end
    }
  end
end
