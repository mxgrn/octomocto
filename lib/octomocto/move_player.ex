defmodule Octomocto.MovePlayer do
  @moduledoc """
  Moves the rows of a player to a user: the rows of a guest when the guest
  registers, and the rows of a user when two users are merged into one (see
  `Octomocto.Accounts`).

  When a new table refers to users or guests, its rows must move here.
  """
  import Ecto.Query

  alias Octomocto.Achievements.UserAchievement
  alias Octomocto.Banners.Close
  alias Octomocto.Friends.Follow
  alias Octomocto.GameSettings.Saved
  alias Octomocto.Guests.Guest
  alias Octomocto.Notifications.Notification
  alias Octomocto.Ratings.Rating
  alias Octomocto.{Achievements, Memory, Repo, Stats, Trains}

  @doc """
  Moves the results, the settings and the closed banners of the guest to
  the user, and deletes the guest. When the user has a row for the same
  game or the same banner, the row of the user stays. Makes no
  notifications, also when a result is now the first in the Best results.
  The user gets the achievements that the guest reached.
  A guest id without rows, or nil, changes nothing.
  """
  def guest_to_user(nil, _user_id), do: :ok

  def guest_to_user(guest_id, user_id) do
    Repo.transact(fn ->
      move_shared({:guest_id, guest_id}, user_id)

      # The settings do not refer to the row of the guest, so the delete of
      # the guest does not delete the settings that did not move
      Repo.delete_all(from s in Saved, where: s.guest_id == ^guest_id)
      Repo.delete_all(from g in Guest, where: g.id == ^guest_id)

      # The guest had a notification to claim them
      Achievements.award_user(user_id, notify: false)
      {:ok, nil}
    end)

    :ok
  end

  @doc """
  Moves the rows of the user `from_id` to the user `to_id`, before the
  delete of the user `from_id`:

    * the results
    * the settings, the closed banners and the ratings: when both users
      have a row for the same game or the same banner, the row of `to_id`
      stays
    * the campaign levels: the best run of the two users stays
    * the achievements: when both users have one, the row of `to_id` stays.
      The user also gets the achievements that only the results of both
      users reach.
    * the follows and the notifications, without those between the two
      users

  The rows that did not move are deleted with the user `from_id`. The
  sign-in tokens do not move.
  """
  def user_to_user(from_id, to_id) do
    Repo.transact(fn ->
      from = {:user_id, from_id}

      move_shared(from, to_id)
      move_new(Rating, :game, from, to_id)
      move_levels(Memory.CampaignLevel, :best_cleared, from_id, to_id)
      move_levels(Trains.CampaignLevel, :best_correct, from_id, to_id)

      move_new(UserAchievement, :achievement, from, to_id)

      move_pairs(Follow, :follower_id, :followed_id, from_id, to_id)
      move_pairs(Follow, :followed_id, :follower_id, from_id, to_id)

      # A user has one `:followed` notification from each actor, one for each
      # achievement (it has no actor), and any number of the other kinds
      followed = from n in Notification, where: n.kind == :followed
      move_pairs(followed, :user_id, :actor_id, from_id, to_id)
      move_pairs(followed, :actor_id, :user_id, from_id, to_id)

      achievements = from n in Notification, where: n.kind == :achievement
      move_new(achievements, :achievement, from, to_id)

      others = from n in Notification, where: n.kind not in [:followed, :achievement]
      move(where(others, [n], n.actor_id != ^to_id), {:user_id, from_id}, to_id)
      move(where(others, [n], n.user_id != ^to_id), {:actor_id, from_id}, to_id)

      Achievements.award_user(to_id)
      {:ok, nil}
    end)

    :ok
  end

  # The rows that both users and guests have
  defp move_shared(owner, user_id) do
    for schema <- Map.values(Stats.result_schemas()), do: move(schema, owner, user_id)
    move_new(Saved, :game, owner, user_id)
    move_new(Close, :banner_id, owner, user_id)
  end

  # The levels that both users played get the best run of the two
  defp move_levels(schema, best, from_id, to_id) do
    Repo.update_all(
      from(l in schema,
        join: other in ^schema,
        on: other.level == l.level and other.user_id == ^from_id,
        where: l.user_id == ^to_id,
        update: [
          set: [
            {^best, fragment("GREATEST(?, ?)", field(l, ^best), field(other, ^best))},
            # LEAST ignores a null
            {:completed_at, fragment("LEAST(?, ?)", l.completed_at, other.completed_at)}
          ]
        ]
      ),
      []
    )

    move_new(schema, :level, {:user_id, from_id}, to_id)
  end

  # Moves the rows that relate the user in the column `field` to a user in
  # the column `other`. There can be only one row for each pair of users, and
  # no row from a user to the same user.
  defp move_pairs(query, field, other, from_id, to_id) do
    taken = from r in query, where: field(r, ^field) == ^to_id, select: field(r, ^other)

    query
    |> where([r], field(r, ^other) != ^to_id and field(r, ^other) not in subquery(taken))
    |> move({field, from_id}, to_id)
  end

  # The `owner` is `{field, id}`: the column of the player, and its value.
  # The user can have only one row for each value of the `key`.
  defp move_new(schema, key, owner, user_id) do
    taken = from r in schema, where: r.user_id == ^user_id, select: field(r, ^key)
    move(from(r in schema, where: field(r, ^key) not in subquery(taken)), owner, user_id)
  end

  defp move(query, {field, id}, user_id) do
    changes =
      if field == :guest_id, do: [guest_id: nil, user_id: user_id], else: [{field, user_id}]

    query
    |> where([r], field(r, ^field) == ^id)
    |> Repo.update_all(set: changes)
  end
end
