// The start and the stop of an Elm game on a game page that is a LiveView,
// such as OctomoctoWeb.MemoryGameLive. The other games start in app.js.
//
// The player enters and leaves such a page without a page load, so the audio
// that a tap started before continues, and the next page shows faster.
//
//   const startMemory = (el, node) => {
//     const memory = window.Elm.Memory.init({node, flags: ...el.dataset... })
//     return () => { ... }
//   }
//   hooks: {MemoryGame: liveGame("Memory", startMemory)}
//   startOnLoad("memory-main", "Memory", startMemory)
//
// The function that starts the game returns a function that stops it. Elm
// cannot end a program, so that function makes it idle: the program gets a
// signal to stop its timers and listeners, and the game leaves its channel.
// Then the browser can free the memory. One page never runs two games.
//
// The element has phx-update="ignore", the id of the game in data-game-id and
// the URL of the compiled Elm program in data-elm-src.

import {exitFullscreen} from "./game_menu"

// The game that runs in this page ({el, stop}), or null
let running = null

// The element of the game page that the browser loaded, not entered from
// another page
let loadedEl = null

// A game ran in this page, so the page can be in full screen
let played = false

const stopGame = () => {
  const game = running
  running = null
  game?.stop()
}

const run = (el, start) => {
  // LiveView can start the next page before it ends the old one
  stopGame()
  // Elm replaces the node, but LiveView needs its element
  const node = document.createElement("div")
  el.append(node)
  running = {el, stop: start(el, node)}
  played = true
}

// After each live navigation. The timeout is for the content of the new page,
// which can come just after the event.
window.addEventListener("phx:page-loading-stop", () => setTimeout(() => {
  // The player left before the LiveView of the game connected: no hook tells it
  if (running && !running.el.isConnected) stopGame()
  // Only a game has the button to end full screen
  if (played && !document.querySelector("[data-game-id]")) {
    played = false
    exitFullscreen()
  }
}))

// Adds the script of the Elm program one time: Elm fails when a program
// registers itself two times. The server compares the tracked files with the
// files of the last deploy, see data-stale below.
const scripts = {}
const loadElm = (program, src) => {
  if (window.Elm?.[program]) return Promise.resolve()

  return scripts[program] ||= new Promise((resolve, reject) => {
    const script = document.createElement("script")
    script.src = src
    script.setAttribute("phx-track-static", "")
    script.onload = resolve
    script.onerror = reject
    document.head.append(script)
  })
}

// Starts the game of a page load at once. The head has its Elm code, so the
// game does not wait for the connection of the LiveView.
export const startOnLoad = (id, program, start) => {
  const el = document.getElementById(id)
  if (!el) return
  loadedEl = el
  if (window.Elm?.[program]) run(el, start)
}

// The hook of the element of the game. LiveView does not mount it again after
// a reconnect.
export const liveGame = (program, start) => ({
  mounted() {
    // startOnLoad started it
    if (running?.el === this.el) return
    // A page load gives the new files after a deploy. It is not necessary
    // two times, so the game of a page load does not start the next one.
    const reload = () => { if (this.el !== loadedEl) window.location.reload() }
    // The player entered from a page with the old files, see MemoryGameLive
    if ("stale" in this.el.dataset && this.el !== loadedEl) return reload()

    // False when the player left before the Elm code came
    const here = () => !this.gone && this.el.isConnected

    loadElm(program, this.el.dataset.elmSrc).then(
      () => { if (here()) run(this.el, start) },
      // The file is not there, for example after a deploy
      () => { if (here()) reload() }
    )
  },

  destroyed() {
    this.gone = true
    // The next game can run already
    if (running?.el === this.el) stopGame()
  },
})

// Loads the Elm program of data-elm-src into the browser cache, on a page from
// which the player enters the game. Safari has no <link rel="prefetch">.
export const PrefetchElm = {
  mounted() {
    this.timer = setTimeout(() => {
      fetch(this.el.dataset.elmSrc, {priority: "low"}).catch(() => {})
    }, 1000)
  },
  destroyed() { clearTimeout(this.timer) },
}
