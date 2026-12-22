defmodule OctomoctoWeb.MemoryGameLive do
  @moduledoc """
  The page of a Memory game. The Elm program `Memory.elm` is the game: this
  view only gives it the data attributes of its element, and LiveView never
  changes the element after that.

  The page is a LiveView, so that a player enters the game from the
  settings or from a list of games without a page load (see
  `OctomoctoWeb.EnterGame`), and leaves it without one (see
  `assets/js/live_game.js`).
  """
  use OctomoctoWeb, :live_view

  alias Octomocto.Memory.Store
  alias OctomoctoWeb.{GamePageComponents, MemoryLive, NextGame}

  def mount(%{"id" => id} = params, _session, socket) do
    locale = socket.assigns.locale

    if state = Store.read(id) do
      {:ok,
       socket
       |> assign(MemoryLive.seo())
       |> assign(
         # The head of the first page load has the Elm code of the game
         elm: "Memory",
         noindex: true,
         id: id,
         index_path: Locale.path(locale, ~p"/memory"),
         settings_path: MemoryLive.settings_path(locale, state),
         change_settings_path: MemoryLive.match_path(locale, state),
         user_token: user_token(socket.assigns.current_scope),
         # The end screen invites the player to try this game
         next_game: NextGame.pick("memory", id),
         welcome: MemoryLive.welcome(params),
         # After a deploy, the browser has the old app.js for the new Elm code
         stale: static_changed?(socket)
       )}
    else
      # Also when the game of an open page ended. The settings replace the
      # game in the history: the Back button must not come to it again.
      {:ok,
       socket
       |> put_flash(:error, gettext("This game does not exist (any more). Start a new one."))
       # Keeps the link source, so that the Memory page can show its welcome line
       |> push_navigate(
         to: Locale.path(locale, ~p"/memory?#{Map.take(params, ["utm_source"])}"),
         replace: true
       )}
    end
  end

  defp user_token(%{user: user}), do: OctomoctoWeb.UserSocket.user_token(user.id)
  defp user_token(nil), do: nil

  # The texts of the game in the language of the page, by the English text,
  # for `Memory.elm`. The game shows a text without a translation in
  # English. The game puts the values into the `{name}` parts.
  defp elm_texts do
    %{
      "Joining the game…" => dgettext("memory", "Joining the game…"),
      "Could not join the game: {reason}" =>
        dgettext("memory", "Could not join the game: {reason}"),
      "Memory" => dgettext("memory", "Memory"),
      "Find the pairs of cards with the same image." =>
        dgettext("memory", "Find the pairs of cards with the same image."),
      "Find the triplets of cards with the same image." =>
        dgettext("memory", "Find the triplets of cards with the same image."),
      "Best results" => dgettext("memory", "Best results"),
      "Turn the sounds on" => dgettext("memory", "Turn the sounds on"),
      "Turn the sounds off" => dgettext("memory", "Turn the sounds off"),
      "Watchers: {count}" => dgettext("memory", "Watchers: {count}"),
      "You are watching this game." => dgettext("memory", "You are watching this game."),
      "Restart game" => dgettext("memory", "Restart game"),
      "Menu" => dgettext("memory", "Menu"),
      "Copied!" => dgettext("memory", "Copied!"),
      "Copy link" => dgettext("memory", "Copy link"),
      "time" => dgettext("memory", "time"),
      "accuracy" => dgettext("memory", "accuracy"),
      "Accuracy" => dgettext("memory", "Accuracy"),
      "Cards" => dgettext("memory", "Cards"),
      "turn" => dgettext("memory", "turn"),
      "{name} (you)" => dgettext("memory", "{name} (you)"),
      "Change the name" => dgettext("memory", "Change the name"),
      "Waiting for players" => dgettext("memory", "Waiting for players"),
      "{players} of {needed} players are in" =>
        dgettext("memory", "{players} of {needed} players are in"),
      "Send the link to the other players. The game starts when all of them are in." =>
        dgettext(
          "memory",
          "Send the link to the other players. The game starts when all of them are in."
        ),
      "Done!" => dgettext("memory", "Done!"),
      "You win!" => dgettext("memory", "You win!"),
      "{name} wins!" => dgettext("memory", "{name} wins!"),
      "The {color} player wins!" => dgettext("memory", "The {color} player wins!"),
      "It's a tie!" => dgettext("memory", "It's a tie!"),
      "Time {time}" => dgettext("memory", "Time {time}"),
      "Accuracy {accuracy}" => dgettext("memory", "Accuracy {accuracy}"),
      "Play again" => dgettext("memory", "Play again"),
      "Change settings" => dgettext("memory", "Change settings"),
      "{name} changes the settings…" => dgettext("memory", "{name} changes the settings…"),
      "The {color} player changes the settings…" =>
        dgettext("memory", "The {color} player changes the settings…"),
      "Or try" => dgettext("memory", "Or try"),
      "Or play" => dgettext("memory", "Or play"),
      "Sign in" => dgettext("memory", "Sign in"),
      "{sign_in} to keep your scores." => dgettext("memory", "{sign_in} to keep your scores."),
      "Support the author" => dgettext("memory", "Support the author"),
      "Level {level}" => dgettext("memory", "Level {level}"),
      "Back to the map" => dgettext("memory", "Back to the map"),
      "Wrong card!" => dgettext("memory", "Wrong card!"),
      "You cleared {cleared} of {cards} cards." =>
        dgettext("memory", "You cleared {cleared} of {cards} cards."),
      "You finished the campaign!" => dgettext("memory", "You finished the campaign!"),
      "Perfect!" => dgettext("memory", "Perfect!"),
      "Level {level} done" => dgettext("memory", "Level {level} done"),
      "Try again" => dgettext("memory", "Try again"),
      "Next level" => dgettext("memory", "Next level"),
      "Daily challenge" => dgettext("memory", "Daily challenge"),
      "No errors" => dgettext("memory", "No errors"),
      "lives" => dgettext("memory", "lives"),
      "Hearts left: {count}" => dgettext("memory", "Hearts left: {count}"),
      "No hearts left!" => dgettext("memory", "No hearts left!"),
      "Results of the day" => dgettext("memory", "Results of the day"),
      "Play the new challenge" => dgettext("memory", "Play the new challenge"),
      "bombs" => dgettext("memory", "bombs"),
      "demining" => dgettext("memory", "demining"),
      "Deminer" => dgettext("memory", "Deminer"),
      "Out" => dgettext("memory", "Out"),
      "You found the last bomb! Turn another bomb now to demine the field, or any other card to play on." =>
        dgettext(
          "memory",
          "You found the last bomb! Turn another bomb now to demine the field, or any other card to play on."
        ),
      "{name} found the last bomb and can demine the field…" =>
        dgettext("memory", "{name} found the last bomb and can demine the field…"),
      "The {color} player found the last bomb and can demine the field…" =>
        dgettext("memory", "The {color} player found the last bomb and can demine the field…"),
      "Demine the field now: turn all other bombs. A wrong card puts you out." =>
        dgettext(
          "memory",
          "Demine the field now: turn all other bombs. A wrong card puts you out."
        ),
      "{name} demines the field…" => dgettext("memory", "{name} demines the field…"),
      "The {color} player demines the field…" =>
        dgettext("memory", "The {color} player demines the field…"),
      "Boom!" => dgettext("memory", "Boom!"),
      "You turned a bomb that was seen." =>
        dgettext("memory", "You turned a bomb that was seen."),
      "The demining failed: the last card was not a bomb." =>
        dgettext("memory", "The demining failed: the last card was not a bomb."),
      "You demined the field!" => dgettext("memory", "You demined the field!"),
      "The field wasn't demined." => dgettext("memory", "The field wasn't demined.")
    }
    |> Map.merge(
      Map.new(GamePageComponents.color_names(), &{&1, GamePageComponents.color_name(&1)})
    )
  end
end
