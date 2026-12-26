defmodule Octomocto.MovePlayer do
  @moduledoc """
  Moves the rows of a player to a user: the rows of a guest when the guest
  registers (see `Octomocto.Accounts`).

  When a new table refers to guests, its rows must move here.
  """
  import Ecto.Query

  alias Octomocto.Banners.Close
  alias Octomocto.GameSettings.Saved
  alias Octomocto.Guests.Guest
  alias Octomocto.{Repo, Stats}

  @doc """
  Moves the results, the settings and the closed banners of the guest to
  the user, and deletes the guest. When the user has a row for the same
  game or the same banner, the row of the user stays. Makes no
  notifications, also when a result is now the first in the Best results.
  A guest id without rows, or nil, changes nothing.
  """
  def guest_to_user(nil, _user_id), do: :ok

  def guest_to_user(guest_id, user_id) do
    Repo.transact(fn ->
      guest = {:guest_id, guest_id}

      for schema <- Map.values(Stats.result_schemas()), do: move(schema, guest, user_id)
      move_new(Saved, :game, guest, user_id)
      move_new(Close, :banner_id, guest, user_id)

      # The settings do not refer to the row of the guest, so the delete of
      # the guest does not delete the settings that did not move
      Repo.delete_all(from s in Saved, where: s.guest_id == ^guest_id)
      Repo.delete_all(from g in Guest, where: g.id == ^guest_id)
      {:ok, nil}
    end)

    :ok
  end

  # The `owner` is `{field, id}`: the column of the player, and its value.
  # The user can have only one row for each value of the `key`.
  defp move_new(schema, key, owner, user_id) do
    taken = from r in schema, where: r.user_id == ^user_id, select: field(r, ^key)
    move(from(r in schema, where: field(r, ^key) not in subquery(taken)), owner, user_id)
  end

  defp move(query, {field, id}, user_id) do
    query
    |> where([r], field(r, ^field) == ^id)
    |> Repo.update_all(set: Keyword.put([{field, nil}], :user_id, user_id))
  end
end
