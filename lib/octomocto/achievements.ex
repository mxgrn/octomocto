defmodule Octomocto.Achievements do
  @moduledoc """
  The achievements of the players. Each one needs a finished game (a saved
  result) in a number of different games.

  Only a user has achievements, one `UserAchievement` row for each. An
  achievement is permanent: the row stays when the site gets a new game,
  and then "Grand Tour" needs one game more.

  A guest has no rows. The achievements that a guest reached come from the
  results, and the guest claims them when the guest registers (see
  `claims/1`): then the results move to the user, and the user gets the
  rows (see `Octomocto.MovePlayer`).

  The names stay in English in all languages.
  """
  import Ecto.Query

  alias Octomocto.Achievements.UserAchievement
  alias Octomocto.{Notifications, Repo, Stats}

  # `games` is the number of different games. The easier ones are first.
  @achievements [
    %{
      id: "testing-the-waters",
      name: "Testing the Waters",
      description: "Finish 3 different games.",
      games: 3
    },
    %{
      id: "grand-tour",
      name: "Grand Tour",
      description: "Finish every game at least once.",
      games: map_size(Stats.result_schemas())
    }
  ]

  @doc "All achievements, the easier ones first."
  def all, do: @achievements

  @doc "The achievement with the id."
  def get(id), do: Enum.find(@achievements, &(&1.id == id))

  @doc "The time when the user got each achievement, by the id of the achievement."
  def earned(user_id) do
    from(a in UserAchievement,
      where: a.user_id == ^user_id,
      select: {a.achievement, a.earned_at}
    )
    |> Repo.all()
    |> Map.new()
  end

  @doc """
  Gives the users among the players of a finished game the achievements
  that they reached with it. Call it after the results are saved.
  """
  def award(players) do
    for %{user_id: user_id} when user_id != nil <- players, do: award_user(user_id)
    :ok
  end

  @doc """
  Gives the user the achievements that the results of the user reach and
  that the user does not have yet. The user gets a notification for each
  one, but not with `notify: false`.
  """
  def award_user(user_id, opts \\ []) do
    earned = earned(user_id)

    if Enum.any?(@achievements, &(not is_map_key(earned, &1.id))) do
      rows =
        for {id, earned_at} <- reached(Stats.first_finished_of(:user_id, user_id)),
            not is_map_key(earned, id),
            do: %{user_id: user_id, achievement: id, earned_at: earned_at}

      # Two games of the user can finish at the same time: only one of them
      # inserts the row and notifies
      {_count, new} =
        Repo.insert_all(UserAchievement, rows,
          on_conflict: :nothing,
          returning: [:achievement]
        )

      if Keyword.get(opts, :notify, true),
        do: Enum.each(new, &Notifications.achievement(user_id, &1.achievement))
    end

    :ok
  end

  @doc """
  The progress of the user (`field` is `:user_id`) or the guest
  (`:guest_id`) `id`:

    * `:achievements`: all achievements, each with `:done`, the number of
      finished games that count, and `:earned_at`, nil when the player did
      not reach it,
    * `:missing`: the ids of the games that the player did not finish.
  """
  def progress(field, id) when field in [:user_id, :guest_id] do
    finished = Stats.first_finished_of(field, id)
    earned = if field == :user_id, do: earned(id), else: Map.new(reached(finished))

    %{
      achievements:
        for achievement <- @achievements do
          Map.merge(achievement, %{
            done: min(map_size(finished), achievement.games),
            earned_at: earned[achievement.id]
          })
        end,
      missing: Enum.sort(Map.keys(Stats.result_schemas()) -- Map.keys(finished))
    }
  end

  @doc """
  The achievements that the guest reached, with `:earned_at`, the last one
  first. The guest gets them after the registration.
  """
  def claims(nil), do: []

  def claims(guest_id) do
    Stats.first_finished_of(:guest_id, guest_id)
    |> reached()
    |> Enum.map(fn {id, earned_at} -> Map.put(get(id), :earned_at, earned_at) end)
    |> Enum.reverse()
  end

  # The pairs {id, time} of the achievements that a player reached, from
  # the time of the first finished game in each game. An achievement for 3
  # games has the time of the third one.
  defp reached(finished) do
    times = finished |> Map.values() |> Enum.sort(DateTime)

    for %{id: id, games: games} <- @achievements, time = Enum.at(times, games - 1), do: {id, time}
  end
end
