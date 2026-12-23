defmodule OctomoctoWeb.NimbleMosaicHTML do
  use OctomoctoWeb, :html

  alias OctomoctoWeb.GamePageComponents

  embed_templates "nimble_mosaic_html/*"

  @doc """
  The texts of the game in the language of the page, by the English text,
  for `NimbleMosaic.elm`. The game shows a text without a translation in
  English. The game puts the values into the `{name}` parts.
  """
  def elm_texts do
    %{
      "Joining the game…" => dgettext("nimble-mosaic", "Joining the game…"),
      "Could not join the game: {reason}" =>
        dgettext("nimble-mosaic", "Could not join the game: {reason}"),
      "Nimble Mosaic" => dgettext("nimble-mosaic", "Nimble Mosaic"),
      "Click the numbers in order. The first click gets the point." =>
        dgettext("nimble-mosaic", "Click the numbers in order. The first click gets the point."),
      "You are watching this game." => dgettext("nimble-mosaic", "You are watching this game."),
      "Watchers: {count}" => dgettext("nimble-mosaic", "Watchers: {count}"),
      "Menu" => dgettext("nimble-mosaic", "Menu"),
      "Restart game" => dgettext("nimble-mosaic", "Restart game"),
      "Turn the sounds on" => dgettext("nimble-mosaic", "Turn the sounds on"),
      "Turn the sounds off" => dgettext("nimble-mosaic", "Turn the sounds off"),
      "Copied!" => dgettext("nimble-mosaic", "Copied!"),
      "Copy link" => dgettext("nimble-mosaic", "Copy link"),
      "{name} (you)" => dgettext("nimble-mosaic", "{name} (you)"),
      # The labels of the clock, above the numbers
      "time" => dgettext("nimble-mosaic", "time"),
      "looking for" => dgettext("nimble-mosaic", "looking for"),
      "Waiting for players" => dgettext("nimble-mosaic", "Waiting for players"),
      "{players} of {needed} players are in" =>
        dgettext("nimble-mosaic", "{players} of {needed} players are in"),
      "Send the link to the other players. The race starts when all of them are in." =>
        dgettext(
          "nimble-mosaic",
          "Send the link to the other players. The race starts when all of them are in."
        ),
      "Done!" => dgettext("nimble-mosaic", "Done!"),
      "Time {time}" => dgettext("nimble-mosaic", "Time {time}"),
      "You win!" => dgettext("nimble-mosaic", "You win!"),
      "{name} wins!" => dgettext("nimble-mosaic", "{name} wins!"),
      "The {color} player wins!" => dgettext("nimble-mosaic", "The {color} player wins!"),
      "It's a tie!" => dgettext("nimble-mosaic", "It's a tie!"),
      "{name} changes the settings…" => dgettext("nimble-mosaic", "{name} changes the settings…"),
      "The {color} player changes the settings…" =>
        dgettext("nimble-mosaic", "The {color} player changes the settings…"),
      "Play again" => dgettext("nimble-mosaic", "Play again"),
      "Change settings" => dgettext("nimble-mosaic", "Change settings"),
      "Best results" => dgettext("nimble-mosaic", "Best results"),
      "Or try" => dgettext("nimble-mosaic", "Or try"),
      "Or play" => dgettext("nimble-mosaic", "Or play"),
      "Sign in" => dgettext("nimble-mosaic", "Sign in"),
      "{sign_in} to keep your scores." =>
        dgettext("nimble-mosaic", "{sign_in} to keep your scores."),
      "Support the author" => dgettext("nimble-mosaic", "Support the author")
    }
    |> Map.merge(
      Map.new(GamePageComponents.color_names(), &{&1, GamePageComponents.color_name(&1)})
    )
  end
end
