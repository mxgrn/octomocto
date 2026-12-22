defmodule Octomocto.TrafficTest do
  use Octomocto.DataCase, async: true

  alias Octomocto.Traffic
  alias Octomocto.Traffic.HourlyCount

  @now ~U[2026-12-23 14:30:00Z]

  defp insert_count(attrs) do
    Repo.insert!(
      struct!(
        %HourlyCount{
          hour: ~U[2026-12-23 14:00:00Z],
          ip: "192.0.2.1",
          user_agent: "",
          last_path: "/",
          count: 1
        },
        attrs
      )
    )
  end

  describe "add_counts/1" do
    test "adds to the row of the same hour, IP and user agent" do
      row = %{
        hour: ~U[2026-12-23 14:00:00Z],
        ip: "192.0.2.1",
        user_agent: "bot",
        last_path: "/",
        count: 10
      }

      Traffic.add_counts([row])
      Traffic.add_counts([%{row | count: 5, last_path: "/pt/memory"}])

      assert [%{count: 15, last_path: "/pt/memory"}] = Repo.all(HourlyCount)
    end
  end

  describe "delete_old/1" do
    test "deletes only the counts from before the last 7 days" do
      insert_count(hour: ~U[2026-12-16 14:00:00Z])
      insert_count(hour: ~U[2026-12-16 15:00:00Z])

      Traffic.delete_old(@now)

      assert [%{hour: ~U[2026-12-16 15:00:00Z]}] = Repo.all(HourlyCount)
    end
  end

  describe "summary/2" do
    test "gives the number of requests and the first hour of the period" do
      insert_count(hour: ~U[2026-12-22 14:00:00Z], count: 100)
      insert_count(hour: ~U[2026-12-22 15:00:00Z], count: 2)
      insert_count(hour: ~U[2026-12-23 14:00:00Z], count: 3)

      assert Traffic.summary(:day, @now) == %{count: 5, first_hour: ~U[2026-12-22 15:00:00Z]}

      assert Traffic.summary(:week, @now) ==
               %{count: 105, first_hour: ~U[2026-12-22 14:00:00Z]}
    end

    test "is empty without requests" do
      assert Traffic.summary(:day, @now) == %{count: 0, first_hour: nil}
    end
  end

  describe "top_ips/3" do
    test "adds the hours of an IP, the most requests first" do
      insert_count(ip: "192.0.2.1", count: 4)
      insert_count(ip: "192.0.2.2", user_agent: "Chrome", count: 1)
      insert_count(ip: "192.0.2.2", user_agent: "bot", count: 3, last_path: "/es")

      insert_count(
        ip: "192.0.2.2",
        user_agent: "bot",
        count: 2,
        hour: ~U[2026-12-23 13:00:00Z],
        last_path: "/old"
      )

      insert_count(ip: "192.0.2.3", count: 1)

      assert [
               %{
                 ip: "192.0.2.2",
                 count: 6,
                 user_agents: [{"bot", 5}, {"Chrome", 1}],
                 last_hour: ~U[2026-12-23 14:00:00Z]
               },
               %{ip: "192.0.2.1", count: 4, user_agents: [{nil, 4}]}
             ] = Traffic.top_ips(:day, 2, @now)
    end

    test "gives the path of the last hour" do
      insert_count(hour: ~U[2026-12-23 13:00:00Z], last_path: "/old")
      insert_count(hour: ~U[2026-12-23 14:00:00Z], last_path: "/new")

      assert [%{last_path: "/new"}] = Traffic.top_ips(:day, 10, @now)
    end

    test "gives only the top 10 user agents of an IP" do
      for n <- 1..12, do: insert_count(user_agent: "bot #{n}", count: n)

      assert [%{user_agents: user_agents, user_agent_count: 12}] =
               Traffic.top_ips(:day, 10, @now)

      assert length(user_agents) == 10
      assert hd(user_agents) == {"bot 12", 12}
    end
  end

  describe "top_user_agents/3" do
    test "groups the versions of a bot by its name" do
      insert_count(ip: "192.0.2.1", user_agent: "Amazonbot/0.1", count: 1)
      insert_count(ip: "192.0.2.2", user_agent: "x (amazonbot/0.2)", count: 2)
      insert_count(ip: "192.0.2.2", user_agent: "curl/8.0", count: 1)

      assert [
               %{
                 name: "amazonbot",
                 bot?: true,
                 count: 3,
                 ip_count: 2,
                 user_agents: [{"x (amazonbot/0.2)", 2}, {"Amazonbot/0.1", 1}]
               },
               %{name: "curl/8.0", bot?: false, count: 1, ip_count: 1}
             ] = Traffic.top_user_agents(:day, 10, @now)
    end

    test "does not take a phone or a link for a bot name" do
      phone = "Mozilla/5.0 (Linux; Android 10; CUBOT X30) Chrome/130.0"
      link = "Mozilla/5.0 (+https://example.com/support/amazonbot)"
      insert_count(user_agent: phone, count: 2)
      insert_count(user_agent: link, count: 1)

      assert [%{name: ^phone, bot?: false}, %{name: ^link, bot?: false}] =
               Traffic.top_user_agents(:day, 10, @now)
    end

    test "groups the requests without a user agent" do
      insert_count(user_agent: "")

      assert [%{name: nil, bot?: false, user_agents: [{nil, 1}]}] =
               Traffic.top_user_agents(:day, 10, @now)
    end
  end
end
