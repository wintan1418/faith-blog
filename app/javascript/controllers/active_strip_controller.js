import { Controller } from "@hotwired/stimulus"

// The inbox's "Active now" strip: a row of people wider than the screen.
// A finger swipes it, but a plain mouse wheel only scrolls up and down and
// the scrollbar is hidden, so on a computer the people past the edge could
// not be reached. This adds:
// - "has-more-start" / "has-more-end" on the strip while there is more to
//   see that way (the stylesheet fades that edge and shows its arrow);
// - previous / next arrows that move the row by most of its width;
// - a focused person (Tab) scrolled fully into view, clear of the arrows.
export default class extends Controller {
  static targets = [ "row", "prev", "next" ]

  connect() {
    this.onScroll = () => this.update()
    this.rowTarget.addEventListener("scroll", this.onScroll, { passive: true })
    this.resizeObserver = new ResizeObserver(() => this.update())
    this.resizeObserver.observe(this.rowTarget)
    this.update()
  }

  disconnect() {
    this.rowTarget.removeEventListener("scroll", this.onScroll)
    this.resizeObserver?.disconnect()
  }

  previous() { this.page(-1) }

  next() { this.page(1) }

  focused(event) {
    const person = event.target.closest(".msg-active-person")
    person?.scrollIntoView({ block: "nearest", inline: "nearest", behavior: this.behavior })
  }

  page(direction) {
    const row = this.rowTarget
    row.scrollBy({ left: direction * Math.max(row.clientWidth * 0.8, 80), behavior: this.behavior })
  }

  update() {
    const row = this.rowTarget
    const max = row.scrollWidth - row.clientWidth
    // Right-to-left pages count scrollLeft down from 0.
    const start = Math.abs(row.scrollLeft)
    const moreStart = start > 1
    const moreEnd = start < max - 1
    this.element.classList.toggle("has-more-start", moreStart)
    this.element.classList.toggle("has-more-end", moreEnd)
    if (this.hasPrevTarget) this.prevTarget.hidden = !moreStart
    if (this.hasNextTarget) this.nextTarget.hidden = !moreEnd
  }

  get behavior() {
    return window.matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth"
  }
}
