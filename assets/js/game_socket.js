// The socket of the channels of a game.
//
// A new socket needs some round trips before the game can join its channel.
// So the tap on an element with data-enter-game, which enters a game without
// a page load, opens the socket at once: it gets ready while LiveView gets
// the page (see OctomoctoWeb.EnterGame).

import {Socket} from "phoenix"

// A tap that enters no game must not keep its socket open
const UNUSED_MS = 15000

const meta = name => document.querySelector(`meta[name='${name}']`)?.content

const open = userToken => {
  const socket = new Socket("/socket", {params: {user_token: userToken, _csrf_token: meta("csrf-token")}})
  socket.connect()
  return socket
}

let early = null

const openEarly = () => {
  if (early) return
  const socket = open(meta("user-token"))
  const timer = setTimeout(() => {
    early = null
    socket.disconnect()
  }, UNUSED_MS)
  early = {socket, timer}
}

// In the capture phase, before LiveView handles the click. A click with a
// modifier key opens the link in a new tab, which has its own socket.
window.addEventListener("click", e => {
  if (e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return
  if (e.target.closest?.("[data-enter-game]")) openEarly()
}, true)

// Gives the early socket to the game, or a new socket after a page load. The
// user is the same: a sign-in and a sign-out load the page.
export const gameSocket = userToken => {
  if (!early) return open(userToken)
  const {socket, timer} = early
  clearTimeout(timer)
  early = null
  return socket
}
