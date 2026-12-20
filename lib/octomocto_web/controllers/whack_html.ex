defmodule OctomoctoWeb.WhackHTML do
  use OctomoctoWeb, :html

  alias OctomoctoWeb.GamePageComponents

  embed_templates "whack_html/*"

  @doc """
  The texts of the game in the language of the page, by the English text,
  for `Whack.elm`. The game shows a text without a translation in English.
  The game puts the values into the `{name}` parts.
  """
  def elm_texts do
    %{
      "Joining the game…" => dgettext("whack", "Joining the game…"),
      "Could not join the game: {reason}" =>
        dgettext("whack", "Could not join the game: {reason}"),
      "Whack-a-Squid" => dgettext("whack", "Whack-a-Squid"),
      "Tap your squids, but not the octopi or the bombs." =>
        dgettext("whack", "Tap your squids, but not the octopi or the bombs."),
      "Tap the squids, but not the bombs." =>
        dgettext("whack", "Tap the squids, but not the bombs."),
      "You are watching this game." => dgettext("whack", "You are watching this game."),
      "Watchers: {count}" => dgettext("whack", "Watchers: {count}"),
      "Menu" => dgettext("whack", "Menu"),
      "Restart game" => dgettext("whack", "Restart game"),
      "Turn the sounds on" => dgettext("whack", "Turn the sounds on"),
      "Turn the sounds off" => dgettext("whack", "Turn the sounds off"),
      "Copied!" => dgettext("whack", "Copied!"),
      "Copy link" => dgettext("whack", "Copy link"),
      "{name} (you)" => dgettext("whack", "{name} (you)"),
      # The name of a hole, for screen readers
      "Hole {number}" => dgettext("whack", "Hole {number}"),
      # The labels of the clock, above the numbers
      "time left" => dgettext("whack", "time left"),
      "score" => dgettext("whack", "score"),
      "Waiting for players" => dgettext("whack", "Waiting for players"),
      "{players} of {needed} players are in" =>
        dgettext("whack", "{players} of {needed} players are in"),
      "Send the link to the other player. The game starts when both of you are in." =>
        dgettext(
          "whack",
          "Send the link to the other player. The game starts when both of you are in."
        ),
      "Time's up!" => dgettext("whack", "Time's up!"),
      "You win!" => dgettext("whack", "You win!"),
      "{name} wins!" => dgettext("whack", "{name} wins!"),
      "The {color} player wins!" => dgettext("whack", "The {color} player wins!"),
      "It's a tie!" => dgettext("whack", "It's a tie!"),
      "Play again" => dgettext("whack", "Play again"),
      "Best results" => dgettext("whack", "Best results"),
      "Or try" => dgettext("whack", "Or try"),
      "Or play" => dgettext("whack", "Or play"),
      "Sign in" => dgettext("whack", "Sign in"),
      "{sign_in} to keep your scores." => dgettext("whack", "{sign_in} to keep your scores."),
      "Support the author" => dgettext("whack", "Support the author")
    }
    |> Map.merge(
      Map.new(GamePageComponents.color_names(), &{&1, GamePageComponents.color_name(&1)})
    )
  end

  @doc """
  The texts with a number in the language of the page, for `Whack.elm`:
  each plural form of the language, by its index in the plural rule (see
  `Gettext.Plural`). The game puts the number into the `{count}` part.
  """
  def elm_plurals do
    %{
      "{count} points" =>
        plural_forms(dngettext_noop("whack", "%{count} point", "%{count} points")),
      "{count} hits" => plural_forms(dngettext_noop("whack", "%{count} hit", "%{count} hits")),
      "{count} misses" =>
        plural_forms(dngettext_noop("whack", "%{count} miss", "%{count} misses")),
      "{count} bombs" => plural_forms(dngettext_noop("whack", "%{count} bomb", "%{count} bombs")),
      "{count} gifts" => plural_forms(dngettext_noop("whack", "%{count} gift", "%{count} gifts"))
    }
  end

  # For each form, a number that has this form gives the text of the form
  defp plural_forms({singular, plural}) do
    locale = Gettext.get_locale(OctomoctoWeb.Gettext)

    for form <- 0..(Gettext.Plural.nplurals(locale) - 1) do
      n = Enum.find(0..200, &(Gettext.Plural.plural(locale, &1) == form))

      OctomoctoWeb.Gettext
      |> Gettext.dngettext("whack", singular, plural, n)
      |> String.replace(Integer.to_string(n), "{count}")
    end
  end
end
