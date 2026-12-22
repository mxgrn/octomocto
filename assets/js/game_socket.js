// The socket of the channels of the games that are LiveView pages.
//
// The socket belongs to the page, not to one game: a game leaves only its
// channel, and the next game joins on the same socket. With no game on it for
// some time, the socket closes.
//
// A new socket needs some round trips before the game can join its channel.
// So the tap on an element with data-enter-game, which enters a game without
// a page load, opens the socket at once: it gets ready while LiveView gets
// the page (see OctomoctoWeb.EnterGame).

import {Socket} from "phoenix"

// Also for a tap that enters no game
const UNUSED_MS = 15000

const meta = name => document.querySelector(`meta[name='${name}']`)?.content

// One object for all connections of the page: each Socket adds listeners to
// the window and never removes them
let socket = null
let userToken
let inUse = false
let timer = null

const open = token => {
  userToken = token
  socket ||= new Socket("/socket", {params: () => ({user_token: userToken, _csrf_token: meta("csrf-token")})})
  // Does nothing when the socket is open
  socket.connect()
}

const closeLater = () => {
  clearTimeout(timer)
  timer = setTimeout(() => socket.disconnect(), UNUSED_MS)
}

// In the capture phase, before LiveView handles the click. A click with a
// modifier key opens the link in a new tab, which has its own socket.
window.addEventListener("click", e => {
  if (inUse || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return
  if (!e.target.closest?.("[data-enter-game]")) return
  open(meta("user-token"))
  closeLater()
}, true)

// Gives the open socket to the game, or opens it. The user is always the
// same: a sign-in and a sign-out load the page. The token of the game page is
// newer than the one in the head.
export const gameSocket = token => {
  clearTimeout(timer)
  inUse = true
  open(token)
  return socket
}

// The game left its channel
export const releaseGameSocket = () => {
  inUse = false
  closeLater()
}
