defmodule OctomoctoWeb.GrazeHTML do
  use OctomoctoWeb, :html

  alias OctomoctoWeb.GamePageComponents

  embed_templates "graze_html/*"

  @doc """
  The texts of the game in the language of the page, by the English text,
  for `Graze.elm`. The game shows a text without a translation in English.
  The game puts the values into the `{name}` parts.
  """
  def elm_texts do
    %{
      "Joining the game…" => dgettext("graze", "Joining the game…"),
      "Could not join the game: {reason}" =>
        dgettext("graze", "Could not join the game: {reason}"),
      "Graze & Dodge" => dgettext("graze", "Graze & Dodge"),
      "Eat the squares, but keep away from the red ones." =>
        dgettext("graze", "Eat the squares, but keep away from the red ones."),
      "You are watching this game." => dgettext("graze", "You are watching this game."),
      "Watchers: {count}" => dgettext("graze", "Watchers: {count}"),
      "Menu" => dgettext("graze", "Menu"),
      "Restart game" => dgettext("graze", "Restart game"),
      "Turn the sounds on" => dgettext("graze", "Turn the sounds on"),
      "Turn the sounds off" => dgettext("graze", "Turn the sounds off"),
      "Copied!" => dgettext("graze", "Copied!"),
      "Copy link" => dgettext("graze", "Copy link"),
      "{name} (you)" => dgettext("graze", "{name} (you)"),
      # The labels of the clock, above the numbers
      "time" => dgettext("graze", "time"),
      "score" => dgettext("graze", "score"),
      # Under the field, when the circle gets the perk
      "Invisible!" => dgettext("graze", "Invisible!"),
      "Waiting for players" => dgettext("graze", "Waiting for players"),
      "{players} of {needed} players are in" =>
        dgettext("graze", "{players} of {needed} players are in"),
      "Send the link to the other players. The game starts when all of them are in." =>
        dgettext(
          "graze",
          "Send the link to the other players. The game starts when all of them are in."
        ),
      # The {points} are a text of `elm_plurals/0`, for example "5 points"
      "You are out with {points}. The others still play." =>
        dgettext("graze", "You are out with {points}. The others still play."),
      "Game over" => dgettext("graze", "Game over"),
      "You win!" => dgettext("graze", "You win!"),
      "{name} wins!" => dgettext("graze", "{name} wins!"),
      "The {color} player wins!" => dgettext("graze", "The {color} player wins!"),
      "It's a tie!" => dgettext("graze", "It's a tie!"),
      "Play again" => dgettext("graze", "Play again"),
      "Best results" => dgettext("graze", "Best results"),
      "Or try" => dgettext("graze", "Or try"),
      "Or play" => dgettext("graze", "Or play"),
      "Sign in" => dgettext("graze", "Sign in"),
      "{sign_in} to keep your scores." => dgettext("graze", "{sign_in} to keep your scores."),
      "Support the author" => dgettext("graze", "Support the author")
    }
    |> Map.merge(
      Map.new(GamePageComponents.color_names(), &{&1, GamePageComponents.color_name(&1)})
    )
  end

  @doc """
  The texts with a number in the language of the page, for `Graze.elm`:
  each plural form of the language, by its index in the plural rule (see
  `Gettext.Plural`). The game puts the number into the `{count}` part.
  """
  def elm_plurals do
    %{
      "{count} points" =>
        plural_forms(dngettext_noop("graze", "%{count} point", "%{count} points"))
    }
  end

  # For each form, a number that has this form gives the text of the form
  defp plural_forms({singular, plural}) do
    locale = Gettext.get_locale(OctomoctoWeb.Gettext)

    for form <- 0..(Gettext.Plural.nplurals(locale) - 1) do
      n = Enum.find(0..200, &(Gettext.Plural.plural(locale, &1) == form))

      OctomoctoWeb.Gettext
      |> Gettext.dngettext("graze", singular, plural, n)
      |> String.replace(Integer.to_string(n), "{count}")
    end
  end
end
