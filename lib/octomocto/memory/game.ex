defmodule Octomocto.Memory.Game do
  @moduledoc """
  One multiplayer Memory game: a field of face-down cards, with sets of 2
  (pairs) or 3 (triplets) cards that have the same image. The players turn
  the cards face up in turns. When the cards of a turn make a set, they go
  off the field, the player gets one point for each card, and the player
  turns more cards. When they do not make a set, they stay face up until
  the next player turns a card, and the turn goes to the next player. The
  game owns the field and the players, and broadcasts each change on the
  `"memory_game:<id>"` PubSub topic as `{:memory_state, state}`.

  The game is for a set number of players (`needed`). Nobody can turn a
  card before the game has all its players. The clock starts with the first
  card.

  Each player is bound to the process that joined (a channel). When that
  process stops, the player stays in the game for a short time, so that
  the same player can join again (for example, after a reconnect). Then
  the player is removed. When all cards are off the field with all players
  still in the game, the game saves the result of each player (see
  `Octomocto.Memory.save_results/4`). The game stops after some time with no
  players.

  A public game is in the lists of the settings page (see
  `Octomocto.Lobby`): in the open games until it has all its players for
  the first time, then in the ongoing games. A game for one player is only
  in the ongoing games. The game sends
  its new row after each change, and nil when its node stops.

  Each player has an accuracy (see `Octomocto.Memory.accuracy/1`): the
  game counts the `correct` and the `errors` flips of the player. Only the
  flips where the player can know the answer are counted (see
  `check_flip/3`). All players see all cards, so the cards that were seen
  (`seen`) are the same for all players.

  A process can also join only to watch (see `Octomocto.Memory.watch/1`).

  A game of the campaign (see `Octomocto.Memory.Campaign`) has one player:
  the signed-in user who started it. Other processes only watch, for
  example from the ongoing games of the settings page. The
  field stops at the first error of the player (`failed`), and the game
  saves the run of the level (see `Octomocto.Memory.Campaign.save_run/3`)
  and a result with the level in its settings.

  A game of the daily challenge (see `Octomocto.Memory.Daily`) has one
  player, the settings of its day (`daily`), and a lock: the number of
  errors that the player can make. The field stops at the next error
  (`failed`), and the game does not save it. A finished field is a result
  with the day of the challenge in its settings, when its first card was
  turned on that day. Else the game does not save it. After that day, the
  game starts no new field.

  The players of a game with 2 or more players play a match: each finished
  field gives a win to its winner (`wins` of the player), or a tie
  (`ties`). Between two fields, one player can change the settings of the
  game on the settings page (see `Octomocto.Memory.edit_settings/3`). The
  player is in `editing` while the page is open, and the other players
  cannot start a field until the player is back.

  In a local game (`local`), all players play on one device: the first
  process that joins holds all seats, and each seat is known by its color.
  A flip from that process is a flip of the player of the turn. The seats
  leave and come back together. A local game is never public. One person
  can hold all its seats, so its results are only for the count of the
  games (see `Octomocto.Stats`): they have no user and no guest, and
  `"local"` in their settings keeps them out of the lists of the settings
  page.

  A field can have bombs (`bombs`): single cards that take the places of 1
  to 3 sets. A bomb is never part of a set. The first player who turns a
  bomb is safe, and the bomb counts as one card of the turn. A player who
  turns a bomb that was seen is out (`dead`): the player keeps the score,
  but has no more turns. The last player who is not out plays alone. The
  field ends when all sets are off the field or all players are out. When
  the only player of a game is out, the field ends (`failed`), and the game
  does not save it.

  When a player turns the last bomb that was not seen as the first card of
  a try, the player can demine the field (`offer`): the next card decides.
  A bomb starts the demining, and another card continues the try as usual.
  When all bombs were
  seen, a player who turns a bomb as the first card of a try must demine
  the field. During the demining (`demining`), the player turns all other
  bombs. A card that is not a bomb puts the player out. When all bombs are
  face up, they go off the field as a set: the player gets the points of a
  set, is a `deminer`, and turns again. The demining is off for now (see
  `demining?/0`): a bomb that was seen always puts the player out.

  The game is registered in the whole cluster, and it writes its state to
  `Octomocto.Memory.Store` after each change. When its node stops, the game
  starts again on another node from that state. Thus the clock uses the
  system time: the monotonic time of one node has no meaning on another
  node.
  """
  use GenServer, restart: :temporary

  alias Octomocto.{DailyChallenge, GameEnd, Lobby, Memory, NextPick, Seats}
  alias Octomocto.Memory.{Board, Campaign, Daily, Store, Themes}

  # How long a player stays after its process stops, when the config of
  # the game does not say (see `Octomocto.Seats`)
  @rejoin_grace_ms Application.compile_env(
                     :octomocto,
                     :memory_rejoin_grace_ms,
                     :timer.seconds(15)
                   )

  def start_link(
        {id, %{theme: theme, set: set, cards: cards, players: needed, public: public} = config}
      )
      when set in [2, 3] and needed in 1..4 and is_boolean(public) do
    true = valid_size?(config, theme, set, cards)
    true = Map.get(config, :bombs, 0) in Board.bomb_counts(set, cards)
    GenServer.start_link(__MODULE__, {id, config}, name: via(id))
  end

  # Starts the game again from its state in the store
  def start_link(%{id: id} = state) do
    GenServer.start_link(__MODULE__, state, name: via(id))
  end

  # A level of the campaign has its own size, which can be smaller than
  # the sizes of the settings page
  defp valid_size?(%{campaign: %{level: level}}, _theme, set, cards),
    do: match?(%{set: ^set, cards: ^cards}, Campaign.get(level))

  defp valid_size?(_config, theme, set, cards), do: cards in Board.sizes(theme, set)

  @doc """
  True when the players can demine a field with bombs. Off for now (the
  `:memory_demining` config), it becomes a setting later.
  """
  def demining?, do: Application.get_env(:octomocto, :memory_demining, false)

  def via(id), do: {:via, :global, {__MODULE__, id}}

  def topic(id), do: "memory_game:" <> id

  def lobby_topic, do: "memory_lobby"

  @doc """
  The row of the game in the lists of the settings page (see
  `Octomocto.Lobby`), or nil when the game is in no list. Each player has
  a `:score` and a `:turn`.
  """
  def lobby_entry(state) do
    Seats.lobby_entry(state, lobby_settings(state), if(state.ready, do: state.ready_at), fn id,
                                                                                            p ->
      %{score: p.score, turn: id == state.turn}
    end)
  end

  @doc """
  The settings of the game in its row of the lists.
  """
  def lobby_settings(state) do
    settings = %{
      theme: state.theme,
      set: state.set,
      cards: state.size,
      # A stored state from before the bombs has no `:bombs`
      bombs: Map.get(state, :bombs, 0)
    }

    # A game of the campaign has its level. Thus it never has the settings
    # of a new game of the settings page.
    cond do
      state.campaign -> Map.put(settings, :campaign, state.campaign.level)
      # A stored state from before the daily challenge has no `:daily`
      state[:daily] -> Map.put(settings, :daily, true)
      true -> settings
    end
  end

  @impl true
  def init({id, config}) do
    # So that terminate/2 runs when the node stops
    Process.flag(:trap_exit, true)
    Seats.schedule_idle_check()

    # One player has no use for a local game, and a local game is never public
    local = Map.get(config, :local, false) and config.players > 1

    config =
      config
      |> Map.put_new(:rejoin_grace_ms, @rejoin_grace_ms)
      |> Map.update!(:public, &(&1 and not local))

    state =
      %{
        # With the theme "random", each new field gets a random theme
        theme: Themes.pick(config.theme, config.set, config.cards),
        random_theme: config.theme == "random",
        set: config.set,
        size: config.cards,
        bombs: Map.get(config, :bombs, 0),
        # The fields of the match that ended with no single winner
        ties: 0,
        # The id of the player on the settings page, see edit_settings/3
        editing: nil,
        # The `:level`, the `:user_id` of the player and the `:theme` choice
        # of a game of the campaign, else nil
        campaign: Map.get(config, :campaign),
        # The `:date` and the lock `:max_errors` (nil for no limit) of a
        # game of the daily challenge, else nil
        daily: Map.get(config, :daily),
        # True when all players play on one device
        local: local
      }
      |> Map.merge(Seats.new(id, config))
      |> new_field()

    store(state)
    {:ok, state}
  end

  # The processes of the players were on the old node. The players can join
  # again during the grace time.
  def init(%{} = state) do
    Process.flag(:trap_exit, true)
    Seats.schedule_idle_check()

    state =
      state
      # A state from before the timings in the config
      |> Map.put_new(:rejoin_grace_ms, @rejoin_grace_ms)
      |> Seats.restore()
      |> Seats.leave_all()
      # A state from before the lists of the settings page
      |> Map.put_new(:ready_at, now())
      # A state from before the accuracy
      |> Map.put_new(:seen, MapSet.new())
      |> Map.update!(:players, fn players ->
        Map.new(players, fn {id, p} ->
          defaults = %{
            correct: 0,
            errors: 0,
            wins: 0,
            dead: false,
            failed_demining: false,
            deminer: false
          }

          {id, Map.merge(defaults, p)}
        end)
      end)
      # A state from before the matches
      |> Map.put_new(:ties, 0)
      |> Map.put(:editing, nil)
      # A state from before the campaign
      |> Map.put_new(:campaign, nil)
      |> Map.put_new(:failed, false)
      # A state from before the daily challenge
      |> Map.put_new(:daily, nil)
      # A state from before the local games
      |> Map.put_new(:local, false)
      # A state from before the bombs
      |> Map.put_new(:bombs, 0)
      |> Map.put_new(:offer, false)
      |> Map.put_new(:demining, false)
      # A state from before the count of the flips
      |> Map.put_new(:flips, 0)
      |> Map.update!(:cards, fn cards -> Enum.map(cards, &Map.put_new(&1, :bomb, false)) end)

    store(state)
    {:ok, state}
  end

  @impl true
  # A join from a node with older code, or from a player who did not come
  # from a list of open games (see `Octomocto.GameProcess.join/9`)
  def handle_call({:join, pid, user_id, name, player_id, guest_id}, from, state),
    do: handle_call({:join, pid, user_id, name, player_id, guest_id, false}, from, state)

  def handle_call({:join, pid, _user_id, _name, player_id, _guest_id, _from_lobby}, _from, state)
      when is_map_key(state.players, player_id) do
    state = rejoin(state, player_id, pid)

    # The player is back from the settings page
    if state.editing == player_id do
      state = %{state | editing: nil}
      publish(state)
      {:reply, {:ok, player_id, public(state)}, state}
    else
      store(state)
      {:reply, {:ok, player_id, public(state)}, state}
    end
  end

  # The next game for all players, see `OctomoctoWeb.NextGame`. Not while a
  # player changes the settings, and not in a local game: the other games
  # have no local games.
  def handle_call({:next_game, _player_id, _page}, _from, %{local: true} = state),
    do: {:reply, nil, state}

  def handle_call({:next_game, player_id, page}, _from, %{editing: nil} = state) do
    {id, state} = Octomocto.GameProcess.next_game(state, player_id, page)
    {:reply, id, state}
  end

  def handle_call({:next_game, _player_id, _page}, _from, state), do: {:reply, nil, state}

  # The process of the settings page holds the seat of the player, see
  # `Octomocto.Memory.edit_settings/3`
  def handle_call({:edit_settings, pid, player_id}, _from, state)
      when is_map_key(state.players, player_id) and state.needed > 1 and
             state.finished_at != nil and state.editing in [nil, player_id] do
    state = state |> rejoin(player_id, pid) |> Map.put(:editing, player_id)

    publish(state)
    {:reply, {:ok, public(state)}, state}
  end

  def handle_call({:edit_settings, _pid, _player_id}, _from, state),
    do: {:reply, {:error, :not_allowed}, state}

  # A new field with the new settings, the same players and the same
  # match. Only the player on the settings page can.
  def handle_call({:change_settings, player_id, settings}, _from, %{editing: player_id} = state)
      when is_binary(player_id) do
    %{theme: theme, set: set, cards: cards} = settings
    bombs = Map.get(settings, :bombs, 0)

    if (theme == "random" or Themes.get(theme) != nil) and set in [2, 3] and
         cards in Board.sizes(theme, set) and bombs in Board.bomb_counts(set, cards) do
      state =
        %{state | theme: Themes.pick(theme, set, cards), set: set, size: cards, editing: nil}
        |> Map.put(:bombs, bombs)
        # A state from before the random theme has no `:random_theme`
        |> Map.put(:random_theme, theme == "random")
        |> new_round()

      publish(state)
      {:reply, :ok, state}
    else
      {:reply, {:error, :not_allowed}, state}
    end
  end

  def handle_call({:change_settings, _player_id, _settings}, _from, state),
    do: {:reply, {:error, :not_allowed}, state}

  def handle_call(:watch, _from, state) do
    {:reply, {:ok, nil, state |> public() |> for_watcher()}, state}
  end

  def handle_call(
        {:join, _pid, _user_id, _name, _player_id, _guest_id, _from_lobby},
        _from,
        state
      )
      when map_size(state.players) >= state.needed do
    {:reply, {:ok, nil, state |> public() |> for_watcher()}, state}
  end

  # Only the user who started a game of the campaign can play it
  def handle_call(
        {:join, _pid, user_id, _name, _player_id, _guest_id, _from_lobby},
        _from,
        %{campaign: %{} = campaign} = state
      )
      when user_id != campaign.user_id do
    {:reply, {:ok, nil, state |> public() |> for_watcher()}, state}
  end

  def handle_call({:join, pid, user_id, name, _player_id, guest_id, from_lobby}, _from, state) do
    fields = %{
      score: 0,
      correct: 0,
      errors: 0,
      # The fields of the match that the player won
      wins: 0,
      # True when the player turned a bomb that was seen, or a card that is
      # not a bomb during a demining (`failed_demining`), see explode/1
      dead: false,
      failed_demining: false,
      # True when the player demined the field
      deminer: false
    }

    {player_id, state} =
      if state.local,
        do: add_local_seats(state, pid, fields),
        else: Seats.add(state, pid, user_id, name, guest_id, from_lobby, fields)

    state =
      state
      |> Map.update!(:turn, &(&1 || player_id))
      |> make_ready()

    publish(state)
    {:reply, {:ok, player_id, public(state)}, state}
  end

  # All seats of a local game, for one process. Gives the id of the first
  # player and the new state. The seats have no user, no guest and no name,
  # because only one of the players can be the user of the device.
  defp add_local_seats(state, pid, fields) do
    joined_at = System.system_time()

    {ids, state} =
      Enum.map_reduce(1..state.needed, state, fn n, state ->
        # The turns are in the order of the seats
        fields = Map.put(fields, :joined_at, joined_at + n)
        Seats.add(state, pid, nil, nil, nil, false, fields)
      end)

    {hd(ids), state}
  end

  # Binds the player to the process again. In a local game, all players.
  defp rejoin(%{local: true} = state, _player_id, pid),
    do: Enum.reduce(Map.keys(state.players), state, &Seats.rejoin(&2, &1, pid))

  defp rejoin(state, player_id, pid), do: Seats.rejoin(state, player_id, pid)

  @impl true
  # One process holds all seats of a local game, with the id of one player
  def handle_cast({:flip, player_id, card_id}, %{local: true, turn: turn} = state)
      when is_map_key(state.players, player_id) and is_binary(turn) and player_id != turn,
      do: handle_cast({:flip, turn, card_id}, state)

  def handle_cast({:flip, player_id, card_id}, %{turn: player_id} = state)
      when is_binary(player_id) and card_id >= 0 and state.ready and state.finished_at == nil do
    # The cards of a missed turn stay face up until the next card
    cards = if state.ongoing, do: state.cards, else: Enum.map(state.cards, &turn_down/1)

    case Enum.at(cards, card_id) do
      %{state: :down} = card ->
        known = known_matches(cards, state.seen)
        flip = check_flip(known, state.seen, card_id)
        # The state before the flip, for the rules of the bombs
        before = state

        state =
          %{state | cards: List.replace_at(cards, card_id, %{card | state: :up}), ongoing: true}
          |> count_flip(player_id, flip)
          |> Map.update!(:seen, &MapSet.put(&1, card_id))
          |> Map.update!(:flips, &(&1 + 1))
          |> Map.update!(:started_at, &(&1 || now()))
          |> after_flip(before, card_id, card, flip, known)
          |> count_win()
          |> save_results()
          |> pick_next(before)

        publish(state)
        {:noreply, state}

      _ ->
        {:noreply, state}
    end
  end

  def handle_cast({:flip, _player_id, _card_id}, state), do: {:noreply, state}

  # A player can restart at any time, but not while a player changes the
  # settings. A field that is not finished is not saved. A game of the
  # daily challenge starts no field after its day: the player starts a
  # game of the new day (see `OctomoctoWeb.MemoryChannel`).
  def handle_cast({:restart, player_id}, %{editing: nil} = state)
      when is_map_key(state.players, player_id) do
    if daily_over?(state) do
      {:noreply, state}
    else
      state = state |> pick_theme() |> new_round()
      publish(state)
      {:noreply, state}
    end
  end

  def handle_cast({:restart, _player_id}, state), do: {:noreply, state}

  # A new field uses the theme choice of the player again: with "random",
  # the theme can change
  defp pick_theme(%{campaign: %{level: level, theme: choice}} = state),
    do: %{state | theme: Campaign.pick_theme(Campaign.get(level), choice)}

  defp pick_theme(%{random_theme: true} = state),
    do: %{state | theme: Themes.pick("random", state.set, state.size)}

  defp pick_theme(state), do: state

  @impl true
  def handle_info({:DOWN, _ref, :process, pid, _reason}, state) do
    # One process holds all seats of a local game
    case for {id, %{pid: ^pid}} <- state.players, do: id do
      [] ->
        {:noreply, state}

      player_ids ->
        state = Enum.reduce(player_ids, state, &Seats.leave(&2, &1))

        # The other players wait for the player on the settings page
        if state.editing in player_ids do
          state = %{state | editing: nil}
          publish(state)
          {:noreply, state}
        else
          store(state)
          {:noreply, state}
        end
    end
  end

  # The player did not join again in the grace time
  def handle_info({:remove, player_id, left}, state) do
    if Seats.remove?(state, player_id, left) do
      state = if state.turn == player_id, do: pass_turn(state), else: state

      # The seats of a local game go together
      state = if state.local, do: %{state | players: %{}}, else: Seats.remove(state, player_id)
      state = if state.players == %{}, do: %{state | turn: nil}, else: state
      publish(state)
      {:noreply, state}
    else
      {:noreply, state}
    end
  end

  def handle_info(:idle_check, state) do
    if state.players == %{} do
      Store.delete(state.id)
      {:stop, :normal, state}
    else
      Seats.schedule_idle_check()
      {:noreply, state}
    end
  end

  # The node stops. The game leaves the lists of the settings page until a
  # player joins it again on another node (see `Octomocto.GameProcess`).
  @impl true
  def terminate(_reason, state) do
    if state.public, do: Lobby.broadcast(__MODULE__, state.id, nil)
  end

  # A new field with zero scores for the same players. The winner of a
  # finished field starts (of the tied players, the one who joined first).
  # After an unfinished field, the player who joined first starts.
  defp new_round(state) do
    order = Seats.order(state)

    turn =
      if state.finished_at,
        do: Enum.max_by(order, &state.players[&1].score),
        else: List.first(order)

    players =
      Map.new(state.players, fn {id, p} ->
        {id,
         %{
           p
           | score: 0,
             correct: 0,
             errors: 0,
             dead: false,
             failed_demining: false,
             deminer: false
         }}
      end)

    %{state | players: players}
    |> Map.drop([:next_game, :next_pick])
    |> new_field()
    |> Map.put(:turn, turn)
    |> make_ready()
  end

  defp new_field(state) do
    theme = Themes.get(state.theme)

    bombs = List.duplicate(%{image: nil, bomb: true, state: :down}, state.bombs)

    cards =
      Enum.take_random(1..theme.cards, div(state.size - state.bombs, state.set))
      |> Enum.flat_map(&List.duplicate(&1, state.set))
      |> Enum.map(&%{image: &1, bomb: false, state: :down})
      |> Kernel.++(bombs)
      |> Enum.shuffle()

    Map.merge(state, %{
      # Groups the saved results of this field
      field_id: Ecto.UUID.generate(),
      cards: cards,
      # The positions of the cards that were face up at some time
      seen: MapSet.new(),
      # The number of accepted flips. A browser shows its own flips before
      # the server confirms them, and this tells it which ones are confirmed.
      flips: 0,
      # The id of the player whose turn it is
      turn: Map.get(state, :turn),
      # True while the player of the turn has turned some cards of a set
      ongoing: false,
      # False until the game has all its players
      ready: false,
      # The time when the game had all its players for this field
      ready_at: nil,
      # The clock starts with the first card
      started_at: nil,
      finished_at: nil,
      # True when a field of the campaign stopped at an error, or when the
      # only player of the game is out
      failed: false,
      # True while the next card of the player of the turn decides if the
      # player demines the field
      offer: false,
      # True while the player of the turn demines the field
      demining: false
    })
  end

  # A game that is ready once does not go back to the list of open games,
  # even when a player leaves later: nobody joins in the middle of a field.
  defp make_ready(%{ready: false} = state) when map_size(state.players) == state.needed do
    %{state | ready: true, ready_at: now(), listed: false}
  end

  defp make_ready(state), do: state

  # The first error stops a field of the campaign, and an error above the
  # lock stops a field of the daily challenge. The cards of the turn stay
  # face up, so that the player sees the error. The `known` cards that the
  # player had to turn are shown too (as :revealed).
  defp end_turn_or_fail(state, :error, known) do
    if over_limit?(state) do
      cards =
        state.cards
        |> Enum.with_index()
        |> Enum.map(fn {card, i} -> if i in known, do: %{card | state: :revealed}, else: card end)

      %{state | cards: cards, failed: true, ongoing: false, finished_at: now()}
    else
      state |> end_turn() |> stop_clock()
    end
  end

  defp end_turn_or_fail(state, _flip, _known), do: state |> end_turn() |> stop_clock()

  # True when the player of the turn has more errors than the game permits
  defp over_limit?(%{campaign: %{}}), do: true

  defp over_limit?(%{daily: %{max_errors: max}} = state) when is_integer(max),
    do: state.players[state.turn].errors > max

  defp over_limit?(_state), do: false

  @doc "True for the state of a game of the daily challenge whose day is over."
  def daily_over?(%{daily: %{date: date}}), do: Date.utc_today() != date
  def daily_over?(_state), do: false

  # The rules of the bombs for the turned card. `before` is the state
  # before the flip. A try starts when no card of the turn is face up.
  defp after_flip(state, before, card_id, card, flip, known) do
    first = not before.ongoing
    seen = MapSet.member?(before.seen, card_id)

    cond do
      before.offer and card.bomb ->
        state = %{state | offer: false, demining: true}
        if all_bombs_up?(state), do: demine(state), else: state

      before.offer ->
        end_turn_or_fail(%{state | offer: false}, flip, known)

      state.demining and not card.bomb ->
        explode(state)

      state.demining ->
        if all_bombs_up?(state), do: demine(state), else: state

      demining?() and card.bomb and seen and first and all_bombs_seen?(before) ->
        %{state | demining: true}

      card.bomb and seen ->
        explode(state)

      demining?() and card.bomb and first and all_bombs_seen?(state) ->
        %{state | offer: true}

      true ->
        end_turn_or_fail(state, flip, known)
    end
  end

  defp all_bombs_seen?(state) do
    state.cards
    |> Enum.with_index()
    |> Enum.all?(fn {card, i} -> not card.bomb or MapSet.member?(state.seen, i) end)
  end

  defp all_bombs_up?(state), do: Enum.all?(state.cards, &(not &1.bomb or &1.state == :up))

  # The player of the turn is out, and the next player who is not out
  # turns. The cards of the turn stay face up, so that all players see the
  # bomb. The field ends when no player is left.
  defp explode(state) do
    state =
      update_in(state.players[state.turn], &%{&1 | dead: true, failed_demining: state.demining})
      |> Map.merge(%{ongoing: false, offer: false, demining: false})

    cond do
      state.needed == 1 -> %{state | failed: true, finished_at: now()}
      Enum.all?(state.players, fn {_id, p} -> p.dead end) -> %{state | finished_at: now()}
      true -> %{state | turn: next_player(state)}
    end
  end

  # All bombs go off the field as a set
  defp demine(state) do
    cards = Enum.map(state.cards, &if(&1.bomb, do: %{&1 | state: :cleared}, else: &1))

    %{state | cards: cards, ongoing: false, demining: false}
    |> update_in([:players, state.turn], &%{&1 | score: &1.score + state.set, deminer: true})
    |> stop_clock()
  end

  # When the face-up cards make a full set, the turn ends: a set goes off
  # the field and the player turns again, and a miss gives the turn to the
  # next player. A bomb is never part of a set.
  defp end_turn(state) do
    up = Enum.filter(state.cards, &(&1.state == :up))

    cond do
      length(up) < state.set ->
        state

      not Enum.any?(up, & &1.bomb) and up |> Enum.map(& &1.image) |> Enum.uniq() |> length() == 1 ->
        cards = Enum.map(state.cards, &if(&1.state == :up, do: %{&1 | state: :cleared}, else: &1))

        %{state | cards: cards, ongoing: false}
        |> update_in([:players, state.turn, :score], &(&1 + state.set))

      true ->
        %{state | ongoing: false, turn: next_player(state)}
    end
  end

  # The positions of the face-down cards that were seen and complete the
  # set of the face-up cards of the turn. nil when the face-up cards cannot
  # make a set (thus before the first flip of a turn, after a miss of a
  # triplet, and with a bomb). The `cards` are the cards before the flip.
  defp known_matches(cards, seen) do
    up = Enum.filter(cards, &(&1.state == :up))

    case up |> Enum.map(& &1.image) |> Enum.uniq() do
      [image] when image != nil ->
        for {%{state: :down, image: ^image}, i} <- Enum.with_index(cards),
            MapSet.member?(seen, i),
            do: i

      _ ->
        nil
    end
  end

  # Tells if the flip of the card is :correct, an :error, or not counted
  # (nil), from the `known` matches (see `known_matches/2`).
  #
  # A flip is counted only when the face-up cards of the turn can still make
  # a set. Then, when a card that completes the set was seen before, the
  # player must turn such a card. When no such card was seen, the player
  # must not turn a card that was seen: it cannot complete the set.
  defp check_flip(known, seen, card_id) do
    cond do
      known == nil -> nil
      known != [] and card_id in known -> :correct
      known != [] -> :error
      MapSet.member?(seen, card_id) -> :error
      true -> nil
    end
  end

  defp count_flip(state, player_id, :correct),
    do: update_in(state.players[player_id].correct, &(&1 + 1))

  defp count_flip(state, player_id, :error),
    do: update_in(state.players[player_id].errors, &(&1 + 1))

  defp count_flip(state, _player_id, nil), do: state

  # Gives the turn to the next player. The cards of an unfinished turn go
  # face down again.
  defp pass_turn(state) do
    cards = if state.ongoing, do: Enum.map(state.cards, &turn_down/1), else: state.cards

    %{
      state
      | cards: cards,
        ongoing: false,
        offer: false,
        demining: false,
        turn: next_player(state)
    }
  end

  defp turn_down(%{state: :up} = card), do: %{card | state: :down}
  defp turn_down(card), do: card

  # The players have their turns in the order in which they joined. A
  # player who is out has no turns. When all others are out, the player of
  # the turn turns again.
  defp next_player(state) do
    order = Seats.order(state)
    {before, rest} = Enum.split_while(order, &(&1 != state.turn))

    (Enum.drop(rest, 1) ++ before ++ Enum.take(rest, 1))
    |> Enum.find(List.first(order), &(not state.players[&1].dead))
  end

  # The field ends when all sets are off the field. Bombs can stay.
  defp stop_clock(state) do
    if Enum.all?(state.cards, &(&1.state == :cleared or &1.bomb)),
      do: %{state | finished_at: now()},
      else: state
  end

  # A finished field of a match gives a win to the player with the most
  # points, or a tie when more players have the most points
  defp count_win(state) when state.finished_at != nil and state.needed > 1 do
    top = state.players |> Map.values() |> Enum.map(& &1.score) |> Enum.max(fn -> 0 end)

    case Enum.filter(state.players, fn {_id, p} -> p.score == top end) do
      [{id, _p}] -> update_in(state.players[id].wins, &(&1 + 1))
      _ -> Map.update!(state, :ties, &(&1 + 1))
    end
  end

  defp count_win(state), do: state

  # The results of a local game are only for the count of the games: its
  # seats have no user and no guest, and "local" in the settings keeps the
  # results out of the lists of the settings page, which look for the exact
  # settings. A local game makes no friends.
  defp save_results(%{local: true} = state)
       when state.finished_at != nil and map_size(state.players) == state.needed do
    settings = state |> result_settings() |> Map.put("local", true)
    elapsed_ms = state.finished_at - state.started_at
    players = Map.values(state.players)
    Memory.save_results(state.field_id, settings, state.theme, elapsed_ms, players)
    state
  end

  defp save_results(%{local: true} = state), do: state

  # A run of the campaign is also a result, also when it stopped at an
  # error: the score is the cleared cards. The level in the settings keeps
  # it out of the lists of the settings page, which look for the exact
  # settings.
  defp save_results(%{campaign: %{} = campaign} = state) when state.finished_at != nil do
    cleared = Enum.count(state.cards, &(&1.state == :cleared))
    Campaign.save_run(campaign.user_id, campaign.level, cleared)

    settings = %{
      "set" => state.set,
      "cards" => state.size,
      "players" => state.needed,
      "campaign" => campaign.level
    }

    elapsed_ms = state.finished_at - state.started_at

    Memory.save_results(
      state.field_id,
      settings,
      state.theme,
      elapsed_ms,
      Map.values(state.players)
    )

    state
  end

  # A run of the daily challenge is a result of its day, when the first
  # card was turned on that day. The day in the settings keeps it out of
  # the lists of the settings page, which look for the exact settings.
  defp save_results(%{daily: %{date: date}} = state)
       when state.finished_at != nil and not state.failed do
    started_on = state.started_at |> DateTime.from_unix!(:millisecond) |> DateTime.to_date()

    if started_on == date do
      settings = Daily.result_settings(date, state.set, state.size, state.bombs)
      elapsed_ms = state.finished_at - state.started_at

      Memory.save_results(
        state.field_id,
        settings,
        state.theme,
        elapsed_ms,
        Map.values(state.players)
      )

      DailyChallenge.broadcast_result(date)
      GameEnd.finished(state)
    else
      state
    end
  end

  defp save_results(state)
       when state.finished_at != nil and map_size(state.players) == state.needed and
              not state.failed do
    players = Map.values(state.players)
    elapsed_ms = state.finished_at - state.started_at
    Memory.save_results(state.field_id, result_settings(state), state.theme, elapsed_ms, players)
    GameEnd.finished(state)
  end

  defp save_results(state), do: state

  # The flip finished the field with all players still in the game: the
  # result screen invites the players to the next game. Not in a local
  # game, whose players have no results, and not in the campaign and the
  # daily challenge, whose result screens show no next game.
  defp pick_next(%{local: true} = state, _before), do: state
  defp pick_next(%{campaign: %{}} = state, _before), do: state
  defp pick_next(%{daily: %{}} = state, _before), do: state

  defp pick_next(%{finished_at: finished_at} = state, %{finished_at: nil})
       when finished_at != nil and map_size(state.players) == state.needed,
       do: NextPick.put(state, "memory")

  defp pick_next(state, _before), do: state

  # A field with bombs has them in the settings, so that its results are
  # not in the lists of the fields with no bombs
  defp result_settings(state) do
    settings = %{"set" => state.set, "cards" => state.size, "players" => state.needed}
    if state.bombs > 0, do: Map.put(settings, "bombs", state.bombs), else: settings
  end

  defp now, do: Seats.now()

  # Writes the state to the store, and sends the new row of the game to the
  # settings pages
  defp store(state), do: Seats.write(state, __MODULE__, Store)

  defp publish(state) do
    store(state)
    Phoenix.PubSub.broadcast(Octomocto.PubSub, topic(state.id), {:memory_state, public(state)})
  end

  @doc """
  The state that the players see, ready to encode as JSON. The images of
  the face-down cards are only in the `board`, see `scrambled_board/1`. A
  browser that only watches gets the state without it, see `for_watcher/1`.
  The `images` are all images of the field in order, so that the browser
  can load them before the cards turn. They do not show where an image is.
  """
  def public(state) do
    players =
      Seats.public_players(state, fn _id, p ->
        %{
          score: p.score,
          # In percent, nil when no flip was counted
          accuracy: Memory.accuracy(p),
          wins: p.wins,
          dead: p.dead,
          failed_demining: p.failed_demining,
          deminer: p.deminer
        }
      end)

    # At the end of the field, the bombs that stay show where they were
    cards =
      Enum.map(state.cards, fn card ->
        card_state =
          if card.bomb and card.state == :down and state.finished_at,
            do: :revealed,
            else: card.state

        %{
          state: card_state,
          image: if(card_state != :down and not card.bomb, do: card.image),
          bomb: card_state != :down and card.bomb
        }
      end)

    elapsed_ms =
      if state.started_at, do: (state.finished_at || now()) - state.started_at, else: 0

    %{
      # The game for the result screen, see `Octomocto.NextPick`
      next_pick: NextPick.public(state),
      theme: state.theme,
      # True when each new field gets a random theme. A state from before
      # the random theme has no `:random_theme`.
      random_theme: Map.get(state, :random_theme, false),
      set: state.set,
      cards: cards,
      images:
        state.cards
        |> Enum.map(& &1.image)
        |> Enum.reject(&is_nil/1)
        |> Enum.uniq()
        |> Enum.sort(),
      # Only after all players are in, so that nobody can study it before
      board: if(state.ready, do: scrambled_board(state.cards)),
      bombs: state.bombs,
      # The bombs that were face up at some time. When all were, a bomb as
      # the first card of a try starts a demining.
      bombs_seen:
        state.cards
        |> Enum.with_index()
        |> Enum.count(fn {card, i} -> card.bomb and MapSet.member?(state.seen, i) end),
      offer: state.offer,
      demining: state.demining,
      layouts: Enum.map(Board.layouts(state.size), &Tuple.to_list/1),
      waiting: not state.ready,
      # The clock runs from the first card
      started: state.started_at != nil,
      finished: state.finished_at != nil,
      elapsed_ms: elapsed_ms,
      turn: state.turn,
      ongoing: state.ongoing,
      flips: state.flips,
      players: players,
      players_needed: state.needed,
      ties: state.ties,
      # The id of the player on the settings page, or nil
      editing: state.editing,
      public: state.public,
      # A stored state from before the local games has no `:local`
      local: Map.get(state, :local, false),
      # The level of a game of the campaign, and the number of levels
      campaign: if(state.campaign, do: %{level: state.campaign.level, levels: Campaign.count()}),
      # The lock of a game of the daily challenge: the errors that the
      # player can make (nil for no limit) and the errors of the player.
      # `over` after the day of the game.
      daily: public_daily(state),
      failed: state.failed,
      # True when the players can demine a field with bombs, see demining?/0
      demining_enabled: demining?()
    }
  end

  # A stored state from before the daily challenge has no `:daily`
  defp public_daily(%{daily: %{} = daily} = state) do
    errors = state.players |> Map.values() |> Enum.map(& &1.errors) |> Enum.sum()
    %{max_errors: daily.max_errors, errors: errors, over: daily_over?(state)}
  end

  defp public_daily(_state), do: nil

  @doc "The state that a browser that only watches sees."
  def for_watcher(state), do: Map.delete(state, :board)

  # The images of all cards by position (0 for a bomb), so that the browser
  # of a player can show a flip before the server confirms it. It is a
  # random key and the images XOR the key, with one byte for each card,
  # thus a theme can have at most 255 images. This is not secure: it only
  # hides the board from a look at the messages in the browser.
  defp scrambled_board(cards) do
    images = for card <- cards, into: <<>>, do: <<card.image || 0>>
    key = :crypto.strong_rand_bytes(byte_size(images))
    Base.encode64(key <> :crypto.exor(key, images))
  end
end
