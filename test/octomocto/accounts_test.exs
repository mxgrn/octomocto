defmodule Octomocto.AccountsTest do
  use Octomocto.DataCase

  alias Octomocto.Accounts

  import Octomocto.AccountsFixtures
  alias Octomocto.Accounts.{User, UserToken}

  describe "get_user_by_email/1" do
    test "does not return the user if the email does not exist" do
      refute Accounts.get_user_by_email("unknown@example.com")
    end

    test "returns the user if the email exists" do
      %{id: id} = user = user_fixture()
      assert %User{id: ^id} = Accounts.get_user_by_email(user.email)
    end
  end

  describe "get_user!/1" do
    test "raises if id is invalid" do
      assert_raise Ecto.NoResultsError, fn ->
        Accounts.get_user!(-1)
      end
    end

    test "returns the user with the given id" do
      %{id: id} = user = user_fixture()
      assert %User{id: ^id} = Accounts.get_user!(user.id)
    end
  end

  describe "role" do
    test "is user for a new user" do
      assert user_fixture().role == :user
    end
  end

  describe "register_user/1" do
    test "requires email to be set" do
      {:error, changeset} = Accounts.register_user(%{})

      assert %{email: ["can't be blank"]} = errors_on(changeset)
    end

    test "validates email when given" do
      {:error, changeset} = Accounts.register_user(%{email: "not valid"})

      assert %{email: ["must have the @ sign and no spaces"]} = errors_on(changeset)
    end

    test "validates maximum values for email for security" do
      too_long = String.duplicate("db", 100)
      {:error, changeset} = Accounts.register_user(%{email: too_long})
      assert "should be at most 160 character(s)" in errors_on(changeset).email
    end

    test "validates email uniqueness" do
      %{email: email} = user_fixture()
      {:error, changeset} = Accounts.register_user(%{email: email})
      assert "has already been taken" in errors_on(changeset).email

      # Now try with the uppercased email too, to check that email case is ignored.
      {:error, changeset} = Accounts.register_user(%{email: String.upcase(email)})
      assert "has already been taken" in errors_on(changeset).email
    end

    test "registers unconfirmed users" do
      email = unique_user_email()
      {:ok, user} = Accounts.register_user(valid_user_attributes(email: email))
      assert user.email == email
      assert is_nil(user.confirmed_at)
    end
  end

  describe "change_user_email/2" do
    test "returns a user changeset" do
      assert %Ecto.Changeset{} = changeset = Accounts.change_user_email(%User{})
      assert changeset.required == [:email]
    end

    test "accepts the email of a user that can be merged" do
      %{email: email} = user_fixture()
      changeset = Accounts.change_user_email(telegram_user_fixture(), %{email: email})
      assert changeset.valid?
    end

    test "rejects the email of a user that cannot be merged" do
      %{email: email} = user_fixture()
      changeset = Accounts.change_user_email(user_fixture(), %{email: email})
      assert "has already been taken" in errors_on(changeset).email
    end
  end

  describe "deliver_user_update_email_instructions/3" do
    setup do
      %{user: user_fixture()}
    end

    test "sends token through notification", %{user: user} do
      token =
        extract_user_token(fn url ->
          Accounts.deliver_user_update_email_instructions(user, "current@example.com", url)
        end)

      {:ok, token} = Base.url_decode64(token, padding: false)
      assert user_token = Repo.get_by(UserToken, token: :crypto.hash(:sha256, token))
      assert user_token.user_id == user.id
      assert user_token.sent_to == user.email
      assert user_token.context == "change:current@example.com"
    end
  end

  describe "update_user_email/2" do
    setup do
      user = unconfirmed_user_fixture()
      email = unique_user_email()

      token =
        extract_user_token(fn url ->
          Accounts.deliver_user_update_email_instructions(%{user | email: email}, user.email, url)
        end)

      %{user: user, token: token, email: email}
    end

    test "updates the email with a valid token", %{user: user, token: token, email: email} do
      assert {:ok, %{email: ^email}} = Accounts.update_user_email(user, token)
      changed_user = Repo.get!(User, user.id)
      assert changed_user.email != user.email
      assert changed_user.email == email
      refute Repo.get_by(UserToken, user_id: user.id)
    end

    test "does not update email with invalid token", %{user: user} do
      assert Accounts.update_user_email(user, "oops") ==
               {:error, :transaction_aborted}

      assert Repo.get!(User, user.id).email == user.email
      assert Repo.get_by(UserToken, user_id: user.id)
    end

    test "does not update email if user email changed", %{user: user, token: token} do
      assert Accounts.update_user_email(%{user | email: "current@example.com"}, token) ==
               {:error, :transaction_aborted}

      assert Repo.get!(User, user.id).email == user.email
      assert Repo.get_by(UserToken, user_id: user.id)
    end

    test "does not update email if token expired", %{user: user, token: token} do
      {1, nil} = Repo.update_all(UserToken, set: [inserted_at: ~N[2020-01-01 00:00:00]])

      assert Accounts.update_user_email(user, token) ==
               {:error, :transaction_aborted}

      assert Repo.get!(User, user.id).email == user.email
      assert Repo.get_by(UserToken, user_id: user.id)
    end
  end

  describe "generate_user_session_token/1" do
    setup do
      %{user: user_fixture()}
    end

    test "generates a token", %{user: user} do
      token = Accounts.generate_user_session_token(user)
      assert user_token = Repo.get_by(UserToken, token: token)
      assert user_token.context == "session"
      assert user_token.authenticated_at != nil

      # Creating the same token for another user should fail
      assert_raise Ecto.ConstraintError, fn ->
        Repo.insert!(%UserToken{
          token: user_token.token,
          user_id: user_fixture().id,
          context: "session"
        })
      end
    end

    test "duplicates the authenticated_at of given user in new token", %{user: user} do
      user = %{user | authenticated_at: DateTime.add(DateTime.utc_now(:second), -3600)}
      token = Accounts.generate_user_session_token(user)
      assert user_token = Repo.get_by(UserToken, token: token)
      assert user_token.authenticated_at == user.authenticated_at
      assert DateTime.compare(user_token.inserted_at, user.authenticated_at) == :gt
    end
  end

  describe "get_user_by_session_token/1" do
    setup do
      user = user_fixture()
      token = Accounts.generate_user_session_token(user)
      %{user: user, token: token}
    end

    test "returns user by token", %{user: user, token: token} do
      assert {session_user, token_inserted_at} = Accounts.get_user_by_session_token(token)
      assert session_user.id == user.id
      assert session_user.authenticated_at != nil
      assert token_inserted_at != nil
    end

    test "does not return user for invalid token" do
      refute Accounts.get_user_by_session_token("oops")
    end

    test "returns user for an old token", %{token: token} do
      dt = ~N[2020-01-01 00:00:00]
      {1, nil} = Repo.update_all(UserToken, set: [inserted_at: dt, authenticated_at: dt])
      assert Accounts.get_user_by_session_token(token)
    end
  end

  describe "get_user_by_magic_link_token/1" do
    setup do
      user = user_fixture()
      {encoded_token, _hashed_token} = generate_user_magic_link_token(user)
      %{user: user, token: encoded_token}
    end

    test "returns user by token", %{user: user, token: token} do
      assert session_user = Accounts.get_user_by_magic_link_token(token)
      assert session_user.id == user.id
    end

    test "does not return user for invalid token" do
      refute Accounts.get_user_by_magic_link_token("oops")
    end

    test "does not return user for expired token", %{token: token} do
      {1, nil} = Repo.update_all(UserToken, set: [inserted_at: ~N[2020-01-01 00:00:00]])
      refute Accounts.get_user_by_magic_link_token(token)
    end
  end

  describe "login_user_by_magic_link/1" do
    test "confirms user and expires tokens" do
      user = unconfirmed_user_fixture()
      refute user.confirmed_at
      {encoded_token, hashed_token} = generate_user_magic_link_token(user)

      assert {:ok, {user, [%{token: ^hashed_token}]}} =
               Accounts.login_user_by_magic_link(encoded_token)

      assert user.confirmed_at
    end

    test "returns user and (deleted) token for confirmed user" do
      user = user_fixture()
      assert user.confirmed_at
      {encoded_token, _hashed_token} = generate_user_magic_link_token(user)
      assert {:ok, {^user, []}} = Accounts.login_user_by_magic_link(encoded_token)
      # one time use only
      assert {:error, :not_found} = Accounts.login_user_by_magic_link(encoded_token)
    end
  end

  describe "delete_user_session_token/1" do
    test "deletes the token" do
      user = user_fixture()
      token = Accounts.generate_user_session_token(user)
      assert Accounts.delete_user_session_token(token) == :ok
      refute Accounts.get_user_by_session_token(token)
    end
  end

  describe "deliver_login_instructions/2" do
    setup do
      %{user: unconfirmed_user_fixture()}
    end

    test "sends token through notification", %{user: user} do
      token =
        extract_user_token(fn url ->
          Accounts.deliver_login_instructions(user, url)
        end)

      {:ok, token} = Base.url_decode64(token, padding: false)
      assert user_token = Repo.get_by(UserToken, token: :crypto.hash(:sha256, token))
      assert user_token.user_id == user.id
      assert user_token.sent_to == user.email
      assert user_token.context == "login"
    end
  end

  describe "get_or_register_user/1" do
    test "registers a user with a new email" do
      email = unique_user_email()
      assert {:ok, %User{email: ^email}} = Accounts.get_or_register_user(email)
    end

    test "returns the user with an existing email" do
      %{id: id, email: email} = user_fixture()
      assert {:ok, %User{id: ^id}} = Accounts.get_or_register_user(email)
    end

    test "gives the display name to a new user" do
      assert {:ok, %User{display_name: "Salty Squid"}} =
               Accounts.get_or_register_user(unique_user_email(), "Salty Squid")
    end
  end

  describe "sign_in_with_google/2" do
    @attrs %{google_id: "123", email: "ada@example.com", name: "Ada Lovelace"}

    test "registers a confirmed user with the display name" do
      assert {:ok, user} = Accounts.sign_in_with_google(@attrs, "Salty Squid")

      assert %User{google_id: "123", email: "ada@example.com", name: "Ada Lovelace"} = user
      assert user.display_name == "Salty Squid"
      assert user.confirmed_at
    end

    test "signs in the user with the Google ID, also when the Google email changed" do
      {:ok, %{id: id}} = Accounts.sign_in_with_google(@attrs, "Salty Squid")

      assert {:ok, %User{id: ^id, email: "ada@example.com", display_name: "Salty Squid"}} =
               Accounts.sign_in_with_google(%{@attrs | email: "new@example.com"}, "Sleepy Seal")
    end

    test "connects Google to the unconfirmed user with the same email" do
      %{id: id, email: email} = unconfirmed_user_fixture()

      assert {:ok, %User{id: ^id, google_id: "123"} = user} =
               Accounts.sign_in_with_google(%{@attrs | email: email}, "Salty Squid")

      assert user.confirmed_at
    end

    test "rejects the email of a user with a different Google account" do
      {:ok, _user} = Accounts.sign_in_with_google(@attrs, "Salty Squid")

      assert Accounts.sign_in_with_google(%{@attrs | google_id: "456"}, "Salty Squid") ==
               {:error, :conflict}
    end
  end

  describe "sign_in_with_telegram/1" do
    test "registers a user with a new Telegram ID" do
      attrs = %{telegram_id: 42, telegram_username: "ada", name: "Ada Lovelace"}

      assert {:ok, user} = Accounts.sign_in_with_telegram(attrs)
      assert %User{telegram_id: 42, telegram_username: "ada", name: "Ada Lovelace"} = user
      assert is_nil(user.email)
    end

    test "updates the username but keeps the name of an existing user" do
      %{id: id} = telegram_user_fixture(%{"id" => "42", "first_name" => "Ada"})

      attrs = %{telegram_id: 42, telegram_username: "new_ada", name: "New Ada"}

      assert {:ok, %User{id: ^id, telegram_username: "new_ada", name: "Ada"}} =
               Accounts.sign_in_with_telegram(attrs)
    end

    test "sets the display name to the first name" do
      attrs = %{telegram_id: 42, first_name: "Ada"}

      assert {:ok, %User{display_name: "Ada"}} = Accounts.sign_in_with_telegram(attrs)
    end

    test "truncates a long first name for the display name" do
      attrs = %{telegram_id: 42, first_name: String.duplicate("a", 40)}

      assert {:ok, user} = Accounts.sign_in_with_telegram(attrs)
      assert user.display_name == String.duplicate("a", 29) <> "…"
    end

    test "keeps the display name of an existing user" do
      user = telegram_user_fixture(%{"id" => "42", "first_name" => "Ada"})
      {:ok, _user} = Accounts.update_user_profile(user, %{display_name: "Countess"})

      assert {:ok, %User{display_name: "Countess"}} =
               Accounts.sign_in_with_telegram(%{telegram_id: 42, first_name: "Ada"})
    end
  end

  describe "update_user_profile/2 (name)" do
    test "trims the name" do
      assert {:ok, %User{display_name: "Ada"}} =
               Accounts.update_user_profile(user_fixture(), %{display_name: " Ada "})
    end

    test "changes a blank name to a random ocean name" do
      user = telegram_user_fixture(%{"first_name" => "Ada"})

      assert {:ok, %User{display_name: name}} =
               Accounts.update_user_profile(user, %{display_name: " "})

      assert name =~ ~r/^\w+ \w+$/
    end

    test "rejects a name longer than 30 characters" do
      attrs = %{display_name: String.duplicate("a", 31)}

      assert {:error, changeset} = Accounts.update_user_profile(user_fixture(), attrs)
      assert "should be at most 30 character(s)" in errors_on(changeset).display_name
    end
  end

  describe "update_user_profile/2 (handle)" do
    test "trims the handle and makes it lowercase" do
      assert {:ok, %User{handle: "ada_99"}} =
               Accounts.update_user_profile(user_fixture(), %{handle: " Ada_99 "})
    end

    test "removes the handle when it is blank" do
      {:ok, user} = Accounts.update_user_profile(user_fixture(), %{handle: "ada"})

      assert {:ok, %User{handle: nil}} = Accounts.update_user_profile(user, %{handle: " "})
    end

    test "rejects a handle with wrong characters or length" do
      for handle <- ["ab", String.duplicate("a", 33), "9lives", "ada-b", "adá"] do
        assert {:error, changeset} =
                 Accounts.update_user_profile(user_fixture(), %{handle: handle})

        assert errors_on(changeset).handle != []
      end
    end

    test "rejects the handle of a different user" do
      {:ok, _user} = Accounts.update_user_profile(user_fixture(), %{handle: "ada"})

      assert {:error, changeset} = Accounts.update_user_profile(user_fixture(), %{handle: "ADA"})
      assert "has already been taken" in errors_on(changeset).handle
    end

    test "rejects the public id of a user or a guest" do
      other = user_fixture() |> Ecto.Changeset.change(public_id: "abcd1234") |> Repo.update!()

      Repo.insert!(%Octomocto.Guests.Guest{
        id: Ecto.UUID.generate(),
        name: "Brave Otter",
        public_id: "efgh5678"
      })

      for handle <- [other.public_id, "efgh5678"] do
        assert {:error, changeset} =
                 Accounts.update_user_profile(user_fixture(), %{handle: handle})

        assert "has already been taken" in errors_on(changeset).handle
      end
    end
  end

  describe "the first sign-in of an account" do
    setup do
      guest_id = Ecto.UUID.generate()

      Octomocto.NimbleMosaic.save_results("a", %{}, 1000, [
        %{user_id: nil, guest_id: guest_id, name: "Brave Otter", score: 5}
      ])

      %{guest_id: guest_id}
    end

    defp games(user), do: Octomocto.Stats.games_of(:user_id, user.id)

    defp sign_in_with_email(user, guest_id) do
      token =
        extract_user_token(&Accounts.deliver_login_instructions(user, &1, guest_id: guest_id))

      {:ok, {user, _tokens}} = Accounts.login_user_by_magic_link(token)
      user
    end

    test "with an email link moves the results of the guest", %{guest_id: guest_id} do
      user = sign_in_with_email(unconfirmed_user_fixture(), guest_id)

      assert games(user) == %{"nimble-mosaic" => 1}
    end

    test "with Telegram moves the results of the guest", %{guest_id: guest_id} do
      {:ok, user} = Accounts.sign_in_with_telegram(%{telegram_id: 42}, guest_id)

      assert games(user) == %{"nimble-mosaic" => 1}
    end

    test "with Google moves the results, also when the email was not confirmed yet", %{
      guest_id: guest_id
    } do
      %{email: email} = unconfirmed_user_fixture()

      {:ok, user} =
        Accounts.sign_in_with_google(%{google_id: "123", email: email}, nil, guest_id)

      assert games(user) == %{"nimble-mosaic" => 1}
    end

    test "a later sign-in does not move the results", %{guest_id: guest_id} do
      %{email: email} = user = user_fixture()
      %{telegram_id: telegram_id} = telegram_user = telegram_user_fixture()

      sign_in_with_email(user, guest_id)
      {:ok, _} = Accounts.sign_in_with_google(%{google_id: "123", email: email}, nil, guest_id)
      {:ok, _} = Accounts.sign_in_with_telegram(%{telegram_id: telegram_id}, guest_id)

      assert games(user) == %{}
      assert games(telegram_user) == %{}
    end
  end

  describe "connect_telegram/2" do
    test "adds the Telegram account to the user" do
      user = user_fixture()

      assert {:ok, %User{telegram_id: 42}} =
               Accounts.connect_telegram(user, %{telegram_id: 42})
    end

    test "merges with an older Telegram user, which stays" do
      telegram_user = telegram_user_fixture(%{"id" => "42"})
      user = user_fixture()

      assert {:ok, merged} = Accounts.connect_telegram(user, %{telegram_id: 42})
      assert merged.id == telegram_user.id
      assert merged.email == user.email
      assert merged.confirmed_at
      refute Repo.get(User, user.id)
    end

    test "moves the results of the newer user to the older user" do
      older = telegram_user_fixture(%{"id" => "42"})
      user = user_fixture()
      Octomocto.NimbleMosaic.save_results("a", %{}, 1000, [%{user_id: user.id, score: 5}])

      {:ok, _merged} = Accounts.connect_telegram(user, %{telegram_id: 42})

      assert Octomocto.Stats.games_of(:user_id, older.id) == %{"nimble-mosaic" => 1}
    end

    test "keeps the handle of the newer user when the older user has none" do
      telegram_user_fixture(%{"id" => "42"})
      {:ok, user} = Accounts.update_user_profile(user_fixture(), %{handle: "ada"})

      assert {:ok, %User{handle: "ada"}} = Accounts.connect_telegram(user, %{telegram_id: 42})
    end

    test "keeps the Google account of the newer user" do
      telegram_user_fixture(%{"id" => "42"})

      {:ok, user} =
        Accounts.sign_in_with_google(%{google_id: "123", email: unique_user_email()}, nil)

      assert {:ok, %User{google_id: "123"}} = Accounts.connect_telegram(user, %{telegram_id: 42})
    end

    test "does not merge with a Telegram user that has an email" do
      telegram_user = telegram_user_fixture()
      Repo.update!(Ecto.Changeset.change(telegram_user, email: unique_user_email()))

      assert Accounts.connect_telegram(user_fixture(), %{telegram_id: telegram_user.telegram_id}) ==
               {:error, :conflict}
    end
  end

  describe "update_user_email/2 for a user without an email" do
    test "adds and confirms the email" do
      user = telegram_user_fixture()
      email = unique_user_email()

      assert {:ok, %User{email: ^email, confirmed_at: %DateTime{}}} =
               Accounts.update_user_email(user, add_email_token(user, email))
    end

    test "merges into the older user with this email" do
      older = user_fixture()
      user = telegram_user_fixture()

      assert {:ok, merged} = Accounts.update_user_email(user, add_email_token(user, older.email))
      assert merged.id == older.id
      assert merged.telegram_id == user.telegram_id
      refute Repo.get(User, user.id)
    end
  end

  defp add_email_token(user, email) do
    extract_user_token(fn url ->
      Accounts.deliver_user_update_email_instructions(%{user | email: email}, nil, url)
    end)
  end
end
