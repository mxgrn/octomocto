// The start of an Elm game on a game page that is a LiveView, such as
// OctomoctoWeb.MemoryGameLive. The other games start in app.js.
//
// The player enters such a page without a page load, so the audio that a tap
// on the page before started continues, and the game shows faster. But the
// player always leaves the page with a page load: an Elm program cannot stop,
// thus its timers, its key listeners and its socket would continue on the
// next page. For the same reason, one page never starts two games.
//
//   const startMemory = (el, node) => {
//     const memory = window.Elm.Memory.init({node, flags: ...el.dataset... })
//   }
//   hooks: {MemoryGame: liveGame("Memory", startMemory)}
//   startOnLoad("memory-main", "Memory", startMemory)
//
// The element has phx-update="ignore", the id of the game in data-game-id and
// the URL of the compiled Elm program in data-elm-src.

// The id of the game that runs in this page
let runningGame = null

// The page load was a load of a game page, not an entry from another page
let direct = false

const run = (el, start) => {
  runningGame = el.dataset.gameId
  // Elm replaces the node, but LiveView needs its element
  const node = document.createElement("div")
  el.append(node)
  start(el, node)
}

// The Back and Forward buttons: the address is already the new one. This
// listener comes before the one of LiveView, because the module loads before
// the LiveSocket connects.
window.addEventListener("popstate", e => {
  if (!runningGame) return
  e.stopImmediatePropagation()
  window.location.reload()
})

// All other live navigation. A game page has no such links, so this is only
// for safety.
window.addEventListener("phx:navigate", ({detail}) => {
  if (runningGame && !detail.patch) window.location.reload()
})

// Adds the script of the Elm program one time: Elm fails when a program
// registers itself two times
const scripts = {}
const loadElm = (program, src) => {
  if (window.Elm?.[program]) return Promise.resolve()

  return scripts[program] ||= new Promise((resolve, reject) => {
    const script = document.createElement("script")
    script.src = src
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
  direct = true
  if (window.Elm?.[program]) run(el, start)
}

// The hook of the element of the game. LiveView does not mount it again after
// a reconnect.
export const liveGame = (program, start) => ({
  mounted() {
    // startOnLoad started it, or a live navigation from a game reloads the page
    if (runningGame) return
    // A new version of the site needs its own app.js, see MemoryGameLive
    if ("stale" in this.el.dataset && !direct) return window.location.reload()

    loadElm(program, this.el.dataset.elmSrc).then(
      () => { if (!this.gone && !runningGame) run(this.el, start) },
      // The file is not there, for example after a deploy. One page load is
      // enough to know it, so a page load does not start the next one.
      () => { if (!this.gone && !direct) window.location.reload() }
    )
  },

  // The player left before the Elm code came
  destroyed() { this.gone = true },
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
