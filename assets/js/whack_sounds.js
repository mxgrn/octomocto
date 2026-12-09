// Sounds for Whack (alpha).

import {audioReady, countdownBeep, gameStart, goBeep, noise, tone} from "./sounds"

const sounds = {
  // The same sound in all games when all players are ready
  start: gameStart,

  // The same countdown and start beeps in all games
  countdown: countdownBeep,
  go: goBeep,

  // A short thump with a bright pop when you whack an octopus
  hit() {
    noise({duration: 0.05, gain: 0.08, filter: 1800, filterEnd: 400})
    tone({freq: 700, freqEnd: 1200, duration: 0.09, gain: 0.12})
  },

  // A soft low tick when another player whacks an octopus
  other_hit() {
    tone({type: "triangle", freq: 320, freqEnd: 220, duration: 0.08, gain: 0.07})
  },

  // A dull knock on an empty hole
  miss() {
    tone({type: "square", freq: 130, duration: 0.1, gain: 0.05, filter: 700})
  },

  // A low noisy boom for a bomb
  boom() {
    noise({duration: 0.45, gain: 0.22, filter: 900, filterEnd: 120})
    tone({freq: 90, freqEnd: 40, duration: 0.4, gain: 0.18})
  },

  // A happy rising tune when you win
  win() {
    ;[523, 659, 784].forEach((freq, i) => tone({freq, start: i * 0.1, duration: 0.2, gain: 0.13}))
    tone({freq: 1047, start: 0.3, duration: 0.6, gain: 0.13})
  },

  // A calm falling tune when you lose, or at the end of a solo game
  lose() {
    tone({freq: 659, duration: 0.3, gain: 0.1})
    tone({freq: 523, start: 0.25, duration: 0.6, gain: 0.1})
  },
}

export function playWhackSound(name) {
  if (audioReady()) sounds[name]?.()
}
