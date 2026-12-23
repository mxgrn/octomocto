defmodule OctomoctoWeb.SudokuHTML do
  use OctomoctoWeb, :html

  alias OctomoctoWeb.GamePageComponents

  embed_templates "sudoku_html/*"

  @doc """
  The texts of the game in the language of the page, by the English text,
  for `Sudoku.elm`. The game shows a text without a translation in
  English. The game puts the values into the `{name}` parts.
  """
  def elm_texts do
    %{
      "Joining the game…" => dgettext("sudoku", "Joining the game…"),
      "Could not join the game: {reason}" =>
        dgettext("sudoku", "Could not join the game: {reason}"),
      "Sudoku Race" => dgettext("sudoku", "Sudoku Race"),
      "{difficulty}. Each row, column and box has each digit one time." =>
        dgettext("sudoku", "{difficulty}. Each row, column and box has each digit one time."),
      "Easy" => dgettext("sudoku", "Easy"),
      "Medium" => dgettext("sudoku", "Medium"),
      "Hard" => dgettext("sudoku", "Hard"),
      "You are watching this game." => dgettext("sudoku", "You are watching this game."),
      "Watchers: {count}" => dgettext("sudoku", "Watchers: {count}"),
      "Menu" => dgettext("sudoku", "Menu"),
      "Restart game" => dgettext("sudoku", "Restart game"),
      "Turn the sounds on" => dgettext("sudoku", "Turn the sounds on"),
      "Turn the sounds off" => dgettext("sudoku", "Turn the sounds off"),
      "Copied!" => dgettext("sudoku", "Copied!"),
      "Copy link" => dgettext("sudoku", "Copy link"),
      "{name} (you)" => dgettext("sudoku", "{name} (you)"),
      # The labels of the clock, above the numbers
      "time" => dgettext("sudoku", "time"),
      "empty" => dgettext("sudoku", "empty"),
      # The names of the cells, for screen readers
      "Row {row}, column {column}, {digit}" =>
        dgettext("sudoku", "Row {row}, column {column}, {digit}"),
      "Row {row}, column {column}, empty" =>
        dgettext("sudoku", "Row {row}, column {column}, empty"),
      "Waiting for players" => dgettext("sudoku", "Waiting for players"),
      "{players} of {needed} players are in" =>
        dgettext("sudoku", "{players} of {needed} players are in"),
      "Send the link to the other players. The game starts when all of them are in." =>
        dgettext(
          "sudoku",
          "Send the link to the other players. The game starts when all of them are in."
        ),
      "Solved!" => dgettext("sudoku", "Solved!"),
      "Time {time}" => dgettext("sudoku", "Time {time}"),
      "You win!" => dgettext("sudoku", "You win!"),
      "{name} wins!" => dgettext("sudoku", "{name} wins!"),
      "The {color} player wins!" => dgettext("sudoku", "The {color} player wins!"),
      "It's a tie!" => dgettext("sudoku", "It's a tie!"),
      "{name} changes the settings…" => dgettext("sudoku", "{name} changes the settings…"),
      "The {color} player changes the settings…" =>
        dgettext("sudoku", "The {color} player changes the settings…"),
      "Play again" => dgettext("sudoku", "Play again"),
      "Change settings" => dgettext("sudoku", "Change settings"),
      "Best results" => dgettext("sudoku", "Best results"),
      "Or try" => dgettext("sudoku", "Or try"),
      "Or play" => dgettext("sudoku", "Or play"),
      "Sign in" => dgettext("sudoku", "Sign in"),
      "{sign_in} to keep your scores." => dgettext("sudoku", "{sign_in} to keep your scores."),
      "Support the author" => dgettext("sudoku", "Support the author")
    }
    |> Map.merge(
      Map.new(GamePageComponents.color_names(), &{&1, GamePageComponents.color_name(&1)})
    )
  end
end
