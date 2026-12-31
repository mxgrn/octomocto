defmodule Octomocto.DataMigrationsTest do
  use Octomocto.DataCase, async: true

  import Octomocto.AccountsFixtures
  import Octomocto.ResultsFixtures

  alias Octomocto.{Achievements, DataMigrations, Notifications}

  test "award_achievements/0 gives the achievements for old results, one time" do
    user = user_fixture()
    finish_games([user_id: user.id], all_games())
    user_fixture()

    assert DataMigrations.award_achievements() == 1
    DataMigrations.award_achievements()

    assert map_size(Achievements.earned(user.id)) == 2

    # The last one is first in the list
    assert Enum.map(Notifications.list(user.id), & &1.achievement) == [
             "grand-tour",
             "testing-the-waters"
           ]
  end
end
