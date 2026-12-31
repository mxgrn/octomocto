// The call to sign in on the result screen of a game, for a guest. The Elm
// game renders the element with its text:
//
//   <octo-sign-in><a href="/signin">Sign in</a> to keep your scores.</octo-sign-in>
//
// When the guest reached an achievement with this game, the element shows
// the achievement and a link to create an account in place of the text (see
// OctomoctoWeb.ClaimChannel, on the socket of the game page).
//
// Elm owns the children of the element. So the achievement is in the shadow
// DOM, in place of the slot of the children, and Elm never sees it. The
// classes of the page do not work there, thus the element has its own CSS.

import {pageGame} from "./game_menu"

const css = `
  :host { display: block; }
  .claim { text-align: center; }
  p { margin: 0; color: white; font-weight: 600; }
  a { display: inline-block; margin-top: 0.25rem; color: white; font-weight: 500; text-underline-offset: 4px; }
  a:hover { opacity: 0.8; }
`

const el = (tag, attrs, ...children) => {
  const node = Object.assign(document.createElement(tag), attrs)
  node.append(...children)
  return node
}

class OctoSignIn extends HTMLElement {
  connectedCallback() {
    if (!this.shadowRoot) this.attachShadow({mode: "open"})
    this.shadowRoot.replaceChildren(el("style", {textContent: css}), el("slot", {}))
    this.join()
  }

  disconnectedCallback() {
    if (this.channel) this.channel.leave()
    this.channel = null
  }

  join() {
    const game = pageGame()
    if (!game) return

    this.channel = game.socket.channel("claims", {locale: document.documentElement.lang})
    this.channel.on("claims", claims => this.show(claims))
    this.channel.join()
      .receive("ok", claims => this.show(claims))
      .receive("error", () => this.disconnectedCallback())
  }

  // A shown achievement stays until the result screen goes away
  show({texts, link}) {
    if (texts.length === 0) return
    this.shadowRoot.replaceChildren(
      el("style", {textContent: css}),
      el("div", {className: "claim"},
        ...texts.map(text => el("p", {textContent: text})),
        el("a", {href: "/signin?claim=true", textContent: link}))
    )
  }
}

customElements.define("octo-sign-in", OctoSignIn)
