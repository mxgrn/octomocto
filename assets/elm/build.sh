#!/bin/sh
# Builds one file per game, so that a game page loads only the code of its game.
# The root layout loads the file that the page names in its `elm` assign.
# Extra arguments, such as --optimize, go to elm make.
set -e
cd "$(dirname "$0")"

for main in Afterglow AfterglowTurns Astronaut Echo Graze Mahjong Memory NimbleMosaic \
  Overlap Schulte SetGame Sudoku Trains Whack; do
  elm make "src/$main.elm" --output "../../priv/static/assets/js/elm/$main.js" "$@"
done
