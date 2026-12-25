import { Controller } from "@hotwired/stimulus"

// The rest of the feed's first page. The server sends the whole page, but
// only the first few cards are live; the others arrive inside a <template>,
// which the browser keeps aside without styling or laying it out. Right after
// the first paint they take the template's place, so the order is exactly
// what the server sent, and a page added by infinite scroll (appended after
// the template) still comes after them.
//
// They also go in at once before Turbo keeps a copy of the page for Back, so
// that copy (and the scroll position it restores) always has every card.
// Infinite scroll waits for them (feed-rest:filled), so the short list in
// the first paint never makes it fetch page two early.
export default class extends Controller {
  connect() {
    this.fill = this.fill.bind(this)
    document.addEventListener("turbo:before-cache", this.fill)
    this.frame = requestAnimationFrame(() => { this.timer = setTimeout(this.fill, 0) })
  }

  disconnect() {
    cancelAnimationFrame(this.frame)
    clearTimeout(this.timer)
    document.removeEventListener("turbo:before-cache", this.fill)
  }

  fill() {
    if (!this.element.isConnected) return
    this.element.replaceWith(this.element.content)
    this.dispatch("filled", { target: document })
  }
}
