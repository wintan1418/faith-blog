import { Controller } from "@hotwired/stimulus"
import { restoreTypingScroll } from "../caret_in_view"

// A reply box that grows with what you type, up to about half the screen,
// then scrolls inside. Emoji and @mentions fire "input" too, so they grow it.
export default class extends Controller {
  connect() {
    this.resize = this.resize.bind(this)
    this.element.addEventListener("input", this.resize)
    this.element.addEventListener("focus", this.resize)
    requestAnimationFrame(this.resize)
  }

  disconnect() {
    this.element.removeEventListener("input", this.resize)
    this.element.removeEventListener("focus", this.resize)
  }

  resize() {
    const el = this.element
    if (!el.isConnected || el.offsetParent === null) return
    const max = Math.max(160, Math.round(window.innerHeight * 0.45))
    const scrolled = el.scrollTop
    el.style.height = "auto"
    const needed = el.scrollHeight + (el.offsetHeight - el.clientHeight)
    el.style.height = `${Math.min(needed, max)}px`
    el.style.overflowY = needed > max ? "auto" : "hidden"
    if (needed > max) restoreTypingScroll(el, scrolled)
  }
}
