defmodule OctomoctoWeb.UserSessionControllerTest do
  use OctomoctoWeb.ConnCase, async: true

  import Octomocto.AccountsFixtures
  import Octomocto.ResultsFixtures
  alias Octomocto.Accounts

  defp has_element?(conn, selector) do
    conn
    |> html_response(200)
    |> LazyHTML.from_document()
    |> LazyHTML.query(selector)
    |> Enum.any?()
  end

  describe "GET /" do
    test "does not show the sign-in forms in the menu of a guest", %{conn: conn} do
      conn = get(conn, ~p"/")

      assert has_element?(conn, "#guest-menu")
      refute has_element?(conn, "#sign-in-form")
    end

    test "the guest menu links to the sign-in page in the language of the page", %{conn: conn} do
      document = conn |> get(~p"/de") |> html_response(200) |> LazyHTML.from_document()

      assert document |> LazyHTML.query("#guest-menu #sign-in-link") |> LazyHTML.attribute("href") ==
               ["/de/signin"]
    end

    test "does not show the sign-in forms to a signed-in user", %{conn: conn} do
      conn = conn |> log_in_user(user_fixture()) |> get(~p"/")

      refute has_element?(conn, "#sign-in-panel")
      assert has_element?(conn, "#sign-out-link")
    end
  end

  describe "GET /signin" do
    test "shows the guest menu to a guest", %{conn: conn} do
      assert conn |> get(~p"/signin") |> has_element?("#guest-menu")
    end

    test "tells search engines not to index the page", %{conn: conn} do
      assert conn |> get(~p"/signin") |> has_element?(~s(meta[name="robots"][content="noindex"]))
    end

    test "sends a signed-in user to the front page", %{conn: conn} do
      conn = conn |> log_in_user(user_fixture()) |> get(~p"/signin")

      assert redirected_to(conn) == ~p"/"
    end

    test "in a language, sends a signed-in user to the front page in the language", %{
      conn: conn
    } do
      conn = conn |> log_in_user(user_fixture()) |> get(~p"/pt/signin")

      assert redirected_to(conn) == ~p"/pt"
    end

    test "after sign-in, a guest goes back to the page of the sign-in link", %{conn: conn} do
      conn =
        conn
        |> init_test_session(user_return_to: "/notifications")
        |> put_req_header("referer", "http://www.example.com/de/memory?cards=12")
        |> get(~p"/signin")

      assert get_session(conn, :user_return_to) == "/de/memory?cards=12"
    end

    test "keeps the return path for a link from another site or a sign-in page", %{conn: conn} do
      for referer <- ["https://google.com/memory", "http://www.example.com/de/signin"] do
        conn =
          conn
          |> init_test_session(user_return_to: "/notifications")
          |> put_req_header("referer", referer)
          |> get(~p"/signin")

        assert get_session(conn, :user_return_to) == "/notifications"
      end
    end

    test "shows the Google button to a guest", %{conn: conn} do
      assert conn |> get(~p"/signin") |> has_element?("#google-sign-in")
    end

    test "in a language, the Telegram button is in the language", %{conn: conn} do
      assert conn |> get(~p"/ru/signin") |> has_element?("#telegram-sign-in[data-lang='ru']")
    end

    test "shows the no-SMS note under the Telegram button", %{conn: conn} do
      assert conn |> get(~p"/signin") |> has_element?("#telegram-no-sms [role='tooltip']")
    end

    test "in a language, the form sends to the page in the language", %{conn: conn} do
      conn = get(conn, ~p"/pt/signin")

      assert has_element?(conn, "#sign-in-panel #sign-in-form[action='/pt/signin']")
    end
  end

  describe "GET /reauth" do
    test "shows only the methods that a signed-in Telegram user has", %{conn: conn} do
      conn = conn |> log_in_user(telegram_user_fixture()) |> get(~p"/reauth")

      assert has_element?(conn, "#telegram-sign-in")
      refute has_element?(conn, "#sign-in-form")
      refute has_element?(conn, "#google-sign-in")
    end

    test "in a language, sends a guest to the sign-in page in the language", %{conn: conn} do
      conn = get(conn, ~p"/pt/reauth")

      assert redirected_to(conn) == ~p"/pt/signin"
    end
  end

  describe "GET /signin/:token" do
    test "renders the confirmation page for an unconfirmed user", %{conn: conn} do
      {token, _hashed_token} = generate_user_magic_link_token(unconfirmed_user_fixture())

      conn = get(conn, ~p"/signin/#{token}")

      assert has_element?(conn, "#confirmation_form")
    end

    test "redirects for an invalid token", %{conn: conn} do
      conn = get(conn, ~p"/signin/invalid-token")

      assert redirected_to(conn) == ~p"/signin"
    end
  end

  describe "POST /signin - magic link request" do
    test "registers a new email and sends a magic link", %{conn: conn} do
      email = unique_user_email()

      conn = post(conn, ~p"/signin", %{"user" => %{"email" => email}})

      assert redirected_to(conn) == ~p"/"
      user = Accounts.get_user_by_email(email)
      assert Octomocto.Repo.get_by!(Accounts.UserToken, user_id: user.id).context == "login"
    end

    test "gives the guest name to a new user", %{conn: conn} do
      email = unique_user_email()

      conn = post(conn, ~p"/signin", %{"user" => %{"email" => email}})

      assert Accounts.get_user_by_email(email).display_name == conn.assigns.guest_name
    end

    test "in a language, goes back to the front page in the language", %{conn: conn} do
      conn = post(conn, ~p"/pt/signin", %{"user" => %{"email" => unique_user_email()}})

      assert redirected_to(conn) == ~p"/pt"
    end

    test "a signed-in user goes back to the sign-in-again page", %{conn: conn} do
      user = user_fixture()

      conn = conn |> log_in_user(user) |> post(~p"/signin", %{"user" => %{"email" => user.email}})

      assert redirected_to(conn) == ~p"/reauth"
    end

    test "rejects an invalid email", %{conn: conn} do
      conn = post(conn, ~p"/signin", %{"user" => %{"email" => "not valid"}})

      assert Phoenix.Flash.get(conn.assigns.flash, :error) == "Enter a valid email."
    end
  end

  describe "POST /signin - magic link" do
    test "signs the user in", %{conn: conn} do
      {token, _hashed_token} = generate_user_magic_link_token(user_fixture())

      conn = post(conn, ~p"/signin", %{"user" => %{"token" => token}})

      assert get_session(conn, :user_token)
      assert redirected_to(conn) == ~p"/"
    end

    test "confirms an unconfirmed user", %{conn: conn} do
      user = unconfirmed_user_fixture()
      {token, _hashed_token} = generate_user_magic_link_token(user)

      post(conn, ~p"/signin", %{"user" => %{"token" => token}})

      assert Accounts.get_user!(user.id).confirmed_at
    end

    test "redirects when the magic link is invalid", %{conn: conn} do
      conn = post(conn, ~p"/signin", %{"user" => %{"token" => "invalid"}})

      refute get_session(conn, :user_token)
      assert redirected_to(conn) == ~p"/signin"
    end
  end

  describe "GET /auth/telegram" do
    test "registers and signs in a new Telegram user", %{conn: conn} do
      conn = get(conn, ~p"/auth/telegram", telegram_params(%{"id" => "42"}))

      assert get_session(conn, :user_token)
      assert conn.resp_cookies["_octomocto_web_user_remember_me"]
      assert Accounts.get_user_by_telegram_id(42)
    end

    test "rejects params with a wrong hash", %{conn: conn} do
      params = %{telegram_params() | "id" => "42"}

      conn = get(conn, ~p"/auth/telegram", params)

      refute get_session(conn, :user_token)
      refute Accounts.get_user_by_telegram_id(42)
    end
  end

  describe "GET /auth/google" do
    test "sends the user to Google with a state from the session", %{conn: conn} do
      conn = get(conn, ~p"/auth/google")

      state = get_session(conn, :google_auth_state)
      assert redirected_to(conn) =~ "https://accounts.google.com/"
      assert redirected_to(conn) =~ "state=#{state}"
    end
  end

  describe "GET /auth/google/callback" do
    test "registers a new user with the guest name and signs in", %{conn: conn} do
      conn = get(conn, ~p"/auth/google")
      guest_name = conn.assigns.guest_name
      stub_google_token(%{"email" => "ada@example.com"})

      conn =
        get(conn, ~p"/auth/google/callback", %{
          "state" => get_session(conn, :google_auth_state),
          "code" => "the-code"
        })

      assert get_session(conn, :user_token)
      assert conn.resp_cookies["_octomocto_web_user_remember_me"]
      assert Accounts.get_user_by_email("ada@example.com").display_name == guest_name
    end

    test "rejects a wrong state", %{conn: conn} do
      conn = get(conn, ~p"/auth/google")
      stub_google_token(%{"email" => "ada@example.com"})

      conn = get(conn, ~p"/auth/google/callback", %{"state" => "wrong", "code" => "the-code"})

      refute get_session(conn, :user_token)
      refute Accounts.get_user_by_email("ada@example.com")
    end
  end

  describe "the results of a guest who registers" do
    # Gives the conn of a guest who finished a game
    defp play_as_guest(conn) do
      conn = get(conn, ~p"/signin")

      Octomocto.NimbleMosaic.save_results("a", %{}, 1000, [
        %{
          user_id: nil,
          guest_id: get_session(conn, "guest_id"),
          name: conn.assigns.guest_name,
          score: 5
        }
      ])

      conn
    end

    defp games(user), do: Octomocto.Stats.games_of(:user_id, user.id)

    test "move when the email link opens in a different browser", %{conn: conn} do
      email = unique_user_email()
      conn |> play_as_guest() |> post(~p"/signin", %{"user" => %{"email" => email}})

      assert_received {:email, %{text_body: body}}
      [path] = Regex.run(~r"/signin/[\w-]+", body)
      "/signin/" <> token = path
      post(build_conn(), ~p"/signin", %{"user" => %{"token" => token}})

      assert games(Accounts.get_user_by_email(email)) == %{"nimble-mosaic" => 1}
    end

    test "move with Telegram", %{conn: conn} do
      conn |> play_as_guest() |> get(~p"/auth/telegram", telegram_params(%{"id" => "42"}))

      assert games(Accounts.get_user_by_telegram_id(42)) == %{"nimble-mosaic" => 1}
    end

    test "move with Google", %{conn: conn} do
      conn = conn |> play_as_guest() |> get(~p"/auth/google")
      stub_google_token(%{"email" => "ada@example.com"})

      get(conn, ~p"/auth/google/callback", %{
        "state" => get_session(conn, :google_auth_state),
        "code" => "the-code"
      })

      assert games(Accounts.get_user_by_email("ada@example.com")) == %{"nimble-mosaic" => 1}
    end
  end

  describe "a guest who claims an achievement" do
    defp sign_in_token(email) do
      assert_received {:email, %{to: [{_name, ^email}], text_body: body}}
      [_, token] = Regex.run(~r"/signin/([\w-]+)", body)
      token
    end

    defp reach_achievement(conn),
      do: finish_games([guest_id: get_session(conn, "guest_id")], ["memory", "trains", "echo"])

    test "opens the profile after the registration", %{conn: conn} do
      conn = get(conn, ~p"/signin?claim=true")
      reach_achievement(conn)
      conn = get(conn, ~p"/auth/telegram", telegram_params(%{"id" => "42"}))

      assert redirected_to(conn) == ~p"/profile"
    end

    test "opens the profile when the email link opens in a different browser", %{conn: conn} do
      email = unique_user_email()
      conn = get(conn, ~p"/signin?claim=true")
      reach_achievement(conn)
      post(conn, ~p"/signin", %{"user" => %{"email" => email}})

      conn = post(build_conn(), ~p"/signin", %{"user" => %{"token" => sign_in_token(email)}})

      assert redirected_to(conn) == ~p"/profile"
    end

    test "with no achievement, an email link in a different browser opens the front page", %{
      conn: conn
    } do
      email = unique_user_email()
      post(conn, ~p"/signin", %{"user" => %{"email" => email}})

      conn = post(build_conn(), ~p"/signin", %{"user" => %{"token" => sign_in_token(email)}})

      assert redirected_to(conn) == ~p"/"
    end
  end

  describe "DELETE /signout" do
    test "signs the user out", %{conn: conn} do
      conn = conn |> log_in_user(user_fixture()) |> delete(~p"/signout")

      assert redirected_to(conn) == ~p"/"
      refute get_session(conn, :user_token)
    end
  end
end
