defmodule Octomocto.Whack.Game do
  @moduledoc """
  One game of Whack: moles come up from the holes of one shared
  board for `@duration_ms`. Some moles are bombs: a whacked bomb takes
  `@bomb_penalty` points. A tap on an empty hole takes `@miss_penalty`
  point. The highest score wins.

  A game is for 1 or 2 players. Each mole that is not a bomb has an
  `:owner`, the player who must whack it. Each player always has `@heads`
  moles on the board. When a mole of a player goes away (a player whacked
  it, or its time is over), a new mole of this player comes up at once, in
  a free hole. Thus a faster player gets more moles. All moles stay up for
  `@lifetime_ms`. The bombs have no owner: one comes up each `@bomb_ms`,
  more or less.

  A mole gives 3, 2 or 1 points, by the time of the tap. The time counts
  from the end of the pop-up animation of the mole in the browser
  (`@popup_ms`), because a player cannot see the mole well before that. A
  tap in the first third of `@lifetime_ms` after it gives 3 points, a tap
  in the second third gives 2 points, and a later tap gives 1 point. A
  player who whacks the mole of the other player takes it down, and the
  owner gets the points that the mole gives at that time.

  The game process ticks every `@tick_ms` while the field runs. The tick
  brings new moles up, and takes the old moles away.
  Each such change is only broadcast (see `Octomocto.RaceServer`). A
  whack changes the scores, so it is published.

  The players see a mole a bit later than the server brings it up, because
  of the network delay, and their taps come to the server late. Thus the
  browser sends the time of the tap (as well as it knows the time of the
  server), and the server judges the tap at this time, as the browser
  does: a tap hits a mole that was up at the tap, or that went down less
  than `@grace_ms` before it (the player still sees it go down). The points
  come from this time too. The game does not accept a time more than
  `@max_lag_ms` before the tap came, and it keeps a mole that went down for
  this time, for the late taps. The hole of such a mole is free for a new
  mole `@lag_ms` after it went down. A tap on a hole whose mole another
  player whacked less than `@lag_ms` ago counts for nothing.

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
    context: Octomocto.Whack,
    kind: "whack"

  alias Octomocto.{RaceServer, Seats}

  @holes 12
  @duration_ms 45_000
  @tick_ms 50
  # Before the start, the tick only waits for the countdown
  @idle_tick_ms 250
  @lag_ms 250
  # The browser accepts a tap on a mole for `lag_ms / 2` after it went down
  # (`tappable` in Whack.elm)
  @grace_ms div(@lag_ms, 2)
  # The oldest time of a tap that the game accepts
  @max_lag_ms 500
  # A whacked mole stays in the state for this time, so that all players
  # see who whacked it. It keeps its hole for this time, so a long time
  # leaves too few free holes for the new moles.
  @whacked_ms 300
  # The moles of each player on the board
  @heads 3
  @lifetime_ms 900
  # The time of the pop-up animation of a mole (`whack-up` in app.css)
  @popup_ms 120
  # The time between two bombs, changed by a random factor
  @bomb_ms 2000
  @bomb_penalty 3
  @miss_penalty 1

  @impl true
  def init_settings(_config), do: %{}

  @impl true
  def new_field(state) do
    schedule_tick(state.field_id, @idle_tick_ms)
    # The `:final_players` are the players at the end of the field, for the
    # result screen: it stays the same when the players leave.
    Map.merge(state, %{moles: [], next_mole_id: 1, next_bomb_at: nil, final_players: nil})
  end

  @impl true
  def new_player(player), do: Map.merge(player, counts())

  @impl true
  def reset_player(player), do: Map.merge(player, counts())

  # The `:gifts` are the moles of the other player that the player whacked
  defp counts, do: %{hits: 0, misses: 0, bombs: 0, gifts: 0}

  # The game starts again on another node: its ticks were on the old node.
  # A mole from older code has no owner and no points, and its state has
  # no `:next_bomb_at` and no `:final_players`.
  @impl true
  def restore(state) do
    schedule_tick(state.field_id, @tick_ms)

    state
    |> Map.put(:moles, Enum.map(state.moles, &Map.merge(%{owner: nil, points: nil}, &1)))
    |> Map.put_new(:next_bomb_at, nil)
    |> Map.put_new(:final_players, nil)
  end

  # The `at` is the time of the tap from the browser, or nil
  @impl true
  def handle_move({:whack, player_id, hole, at}, state)
      when is_map_key(state.players, player_id) and is_integer(hole) and hole >= 0 and
             hole < @holes do
    now = RaceServer.now()

    if running?(state, now) do
      whack(state, player_id, hole, tap_time(at, now), now)
    else
      {:ignore, :ok, state}
    end
  end

  # A tap from older code
  def handle_move({:whack, player_id, hole}, state),
    do: handle_move({:whack, player_id, hole, nil}, state)

  def handle_move(_move, state), do: {:ignore, :ok, state}

  defp tap_time(at, now) when is_number(at), do: at |> max(now - @max_lag_ms) |> min(now)
  defp tap_time(_at, now), do: now

  defp whack(state, player_id, hole, at, now) do
    case Enum.find(state.moles, &(&1.hole == hole and hittable?(&1, at))) do
      nil ->
        if Enum.any?(state.moles, &(&1.hole == hole and whacked_since?(&1, now - @lag_ms))) do
          # Another player was faster
          {:ignore, :ok, state}
        else
          state = update_player(state, player_id, -@miss_penalty, :misses)
          {:publish, :ok, state}
        end

      %{kind: :bomb} = mole ->
        state
        |> hit(mole, player_id, -@bomb_penalty, now)
        |> update_player(player_id, -@bomb_penalty, :bombs)
        |> then(&{:publish, :ok, &1})

      mole ->
        points = mole_points(mole, at)
        # The owner gets the next mole at once
        state = state |> hit(mole, player_id, points, now) |> add_moles(now)

        # The mole of a player who left the game is for all players
        state =
          if mole.owner == player_id or not is_map_key(state.players, mole.owner) do
            update_player(state, player_id, points, :hits)
          else
            state
            |> update_player(mole.owner, points, nil)
            |> update_player(player_id, 0, :gifts)
          end

        {:publish, :ok, state}
    end
  end

  # The points of a mole for a tap at the time `at`
  defp mole_points(mole, at) do
    third = @lifetime_ms / 3
    counted = at - mole.from - @popup_ms

    cond do
      counted < third -> 3
      counted < 2 * third -> 2
      true -> 1
    end
  end

  # The `points` are the points that the whack gave or took
  defp hit(state, mole, player_id, points, now) do
    moles =
      Enum.map(state.moles, fn m ->
        if m.id == mole.id, do: %{m | hit_by: player_id, hit_at: now, points: points}, else: m
      end)

    %{state | moles: moles}
  end

  # A player from older code has no `:gifts`
  defp update_player(state, player_id, points, count) do
    update_in(state.players[player_id], fn p ->
      p = Map.update!(p, :score, &(&1 + points))
      if count, do: Map.update(p, count, 1, &(&1 + 1)), else: p
    end)
  end

  # The mole is up and nobody whacked it at the time `t`
  defp up?(mole, t), do: mole.hit_by == nil and mole.until >= t

  # A tap at the time `at` hits the mole
  defp hittable?(mole, at),
    do: mole.hit_by == nil and mole.from <= at and at <= mole.until + @grace_ms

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
        {:publish, %{state | moles: [], finished_at: end_at(state), final_players: state.players}}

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
    kept = Enum.reject(state.moles, &gone?(&1, now))

    new_state = %{state | moles: kept} |> add_moles(now) |> add_bomb(now)

    if new_state.moles != state.moles, do: {:broadcast, new_state}, else: {:ignore, new_state}
  end

  defp gone?(mole, now) do
    if mole.hit_by,
      do: mole.hit_at + @whacked_ms < now,
      else: mole.until + @grace_ms + @max_lag_ms < now
  end

  # The mole keeps its hole: it is up, or it went down a moment ago, or a
  # player whacked it a moment ago
  defp busy?(mole, now) do
    if mole.hit_by,
      do: mole.hit_at + @whacked_ms >= now,
      else: mole.until + @lag_ms >= now
  end

  # Brings up a new mole for each mole that a player has less than
  # `@heads`. A mole waits for the next tick when no hole is free.
  defp add_moles(state, now) do
    missing =
      for id <- Map.keys(state.players),
          have = Enum.count(state.moles, &(&1.owner == id and up?(&1, now))),
          _ <- 1..(@heads - have)//1,
          do: id

    Enum.reduce(missing, state, fn id, state ->
      if hole = free_hole(state, now), do: add_mole(state, :mole, id, hole, now), else: state
    end)
  end

  defp add_bomb(state, now) do
    next_bomb_at = state.next_bomb_at || bomb_time(state.started_at)
    state = %{state | next_bomb_at: next_bomb_at}

    if next_bomb_at <= now do
      state = %{state | next_bomb_at: bomb_time(now)}
      if hole = free_hole(state, now), do: add_mole(state, :bomb, nil, hole, now), else: state
    else
      state
    end
  end

  defp bomb_time(from), do: from + round(@bomb_ms * (0.75 + :rand.uniform() * 0.5))

  defp free_hole(state, now) do
    busy = for mole <- state.moles, busy?(mole, now), do: mole.hole

    case Enum.to_list(0..(@holes - 1)) -- busy do
      [] -> nil
      holes -> Enum.random(holes)
    end
  end

  defp add_mole(state, kind, owner, hole, now) do
    mole = %{
      id: state.next_mole_id,
      hole: hole,
      kind: kind,
      owner: owner,
      from: now,
      until: now + @lifetime_ms,
      hit_by: nil,
      hit_at: nil,
      points: nil
    }

    %{state | moles: state.moles ++ [mole], next_mole_id: state.next_mole_id + 1}
  end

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
      popup_ms: @popup_ms,
      moles:
        Enum.map(state.moles, fn mole ->
          Map.take(mole, [:id, :hole, :kind, :owner, :from, :until, :hit_by, :points])
        end),
      counts:
        for {id, p} <- state.final_players || state.players do
          %{id: id, hits: p.hits, misses: p.misses, bombs: p.bombs, gifts: Map.get(p, :gifts, 0)}
        end,
      final_players: final_players(state)
    }
  end

  defp final_players(%{final_players: nil}), do: nil

  defp final_players(%{final_players: players}) do
    Seats.public_players(%{players: players}, fn _id, p -> %{score: p.score} end)
  end
end
