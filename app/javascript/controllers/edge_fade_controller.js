import { Controller } from "@hotwired/stimulus"

// A row that scrolls sideways (tabs, chips): fades the edge that has more to
// scroll to, so people can tell there's more, and keeps the current item in view.
// Styles: edge_fade.css (.is-more-left / .is-more-right).
export default class extends Controller {
  connect() {
    this.onScroll = () => this.mark()
    this.element.addEventListener("scroll", this.onScroll, { passive: true })
    window.addEventListener("resize", this.onScroll)
    requestAnimationFrame(() => {
      const current = this.element.querySelector("[aria-current], .is-active")
      if (current && this.element.scrollWidth > this.element.clientWidth) {
        this.element.scrollLeft = Math.max(0, current.offsetLeft - (this.element.clientWidth - current.offsetWidth) / 2)
      }
      this.mark()
    })
  }

  disconnect() {
    this.element.removeEventListener("scroll", this.onScroll)
    window.removeEventListener("resize", this.onScroll)
  }

  mark() {
    const el = this.element
    const max = el.scrollWidth - el.clientWidth
    el.classList.toggle("is-more-left", el.scrollLeft > 4)
    el.classList.toggle("is-more-right", el.scrollLeft < max - 4)
  }
}
