import { Controller } from "@hotwired/stimulus"

// An inbox row on a phone: swipe it left to show Read and Archive underneath,
// the way chat apps do. Opening one row closes any other; a tap elsewhere or a
// swipe back closes it. Styles: inbox_swipe.css.
export default class extends Controller {
  static targets = ["row", "acts"]
  static values = { readUrl: String }

  connect() {
    this.start = this.start.bind(this)
    this.move = this.move.bind(this)
    this.end = this.end.bind(this)
    this.rowTarget.addEventListener("touchstart", this.start, { passive: true })
    this.rowTarget.addEventListener("touchmove", this.move, { passive: false })
    this.rowTarget.addEventListener("touchend", this.end)
    this.rowTarget.addEventListener("touchcancel", this.end)
    this.onClickRow = (event) => {
      // A tap on an open row closes it instead of opening the chat.
      if (this.element.classList.contains("is-open")) { event.preventDefault(); this.close() }
    }
    this.rowTarget.addEventListener("click", this.onClickRow)
    this.onOtherOpened = (event) => { if (event.detail !== this.element) this.close() }
    document.addEventListener("swipe-row:opened", this.onOtherOpened)
  }

  disconnect() {
    document.removeEventListener("swipe-row:opened", this.onOtherOpened)
  }

  get width() { return this.actsTarget.offsetWidth || 160 }

  start(event) {
    const t = event.touches[0]
    this.x0 = t.clientX
    this.y0 = t.clientY
    this.base = this.element.classList.contains("is-open") ? -this.width : 0
    this.dragging = null
  }

  move(event) {
    if (this.x0 == null) return
    const t = event.touches[0]
    const dx = t.clientX - this.x0
    const dy = t.clientY - this.y0
    // Decide once: a sideways swipe, or a scroll down the list.
    if (this.dragging === null) {
      if (Math.abs(dx) < 8 && Math.abs(dy) < 8) return
      this.dragging = Math.abs(dx) > Math.abs(dy)
      if (this.dragging) this.element.classList.add("is-dragging")
    }
    if (!this.dragging) return
    event.preventDefault()
    const offset = Math.min(0, Math.max(-this.width - 24, this.base + dx))
    this.rowTarget.style.setProperty("--swipe-x", `${offset}px`)
  }

  end() {
    if (this.dragging) {
      const offset = parseFloat(this.rowTarget.style.getPropertyValue("--swipe-x")) || 0
      offset < -this.width / 2 ? this.open() : this.close()
    }
    this.x0 = null
    this.dragging = null
    this.element.classList.remove("is-dragging")
  }

  open() {
    this.element.style.setProperty("--swipe-open", `${this.width}px`)
    this.element.classList.add("is-open")
    this.rowTarget.style.removeProperty("--swipe-x")
    document.dispatchEvent(new CustomEvent("swipe-row:opened", { detail: this.element }))
  }

  close() {
    this.element.classList.remove("is-open")
    this.rowTarget.style.removeProperty("--swipe-x")
  }

  async markRead(event) {
    const button = event.currentTarget
    button.disabled = true
    const token = document.querySelector("meta[name='csrf-token']")?.content
    try {
      const response = await fetch(this.readUrlValue, {
        method: "POST",
        headers: { "X-CSRF-Token": token, Accept: "application/json" },
        credentials: "same-origin"
      })
      if (!response.ok) throw new Error(response.status)
      this.rowTarget.classList.remove("is-unread")
      this.rowTarget.querySelector(".msg-row-unread")?.remove()
      button.remove()
      this.close()
    } catch {
      button.disabled = false
    }
  }
}
