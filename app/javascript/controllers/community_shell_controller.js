import { Controller } from "@hotwired/stimulus"

// The community workspace fills the screen between the site's top bar and
// (on phones) its bottom bar, so the message list scrolls on its own and the
// message box stays put. This measures that space, and opens and closes the
// side menu on phones.
export default class extends Controller {
  connect() {
    this.fit = () => this.size()
    window.addEventListener("resize", this.fit)
    window.visualViewport?.addEventListener("resize", this.fit)
    this.size()
    // Fonts and late images can move the top bar by a few pixels.
    this.late = setTimeout(this.fit, 400)
  }

  disconnect() {
    window.removeEventListener("resize", this.fit)
    window.visualViewport?.removeEventListener("resize", this.fit)
    clearTimeout(this.late)
  }

  size() {
    const top = this.element.getBoundingClientRect().top + window.scrollY
    const bar = document.querySelector(".fc-bottom-nav")
    const barHeight = bar && getComputedStyle(bar).display !== "none" ? bar.getBoundingClientRect().height : 0
    const visible = window.visualViewport ? window.visualViewport.height : window.innerHeight
    // With the keyboard up the bottom bar is behind it, so it takes no room.
    const keyboard = window.innerHeight - visible > 120
    const height = Math.max(320, visible - top - (keyboard ? 0 : barHeight))
    this.element.style.setProperty("--csl-h", height + "px")
  }

  open() { this.element.classList.add("is-menu-open") }
  close() { this.element.classList.remove("is-menu-open") }
}
