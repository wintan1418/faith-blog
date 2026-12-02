import { Controller } from "@hotwired/stimulus"

// "What's new" walk-through: slides glide across, the emoji pops in on each one,
// and finishing (or closing) remembers it so it never shows again.
export default class extends Controller {
  static targets = ["track", "slide", "dot", "next", "back"]
  static values = { seenUrl: String }

  connect() {
    this.index = 0
    // Closing only counts as "seen" once it has really been on screen for a
    // moment: the app closes open dialogs when it moves to another page, and
    // that mustn't mark it seen before anyone read it.
    this.onClose = () => { if (this.shownAt && Date.now() - this.shownAt > 1500) this.markSeen() }
    this.element.addEventListener("close", this.onClose)
    this.bindSwipe()
    this.openTimer = setTimeout(() => this.open(), 700)
  }

  // Wait for the start screen to go (longer at Christmas) and for any other
  // dialog, so it opens where it can be seen.
  open() {
    if (!this.element.isConnected || this.element.open) return
    if (document.getElementById("fc-splash") || document.querySelector("dialog[open]")) {
      this.openTimer = setTimeout(() => this.open(), 400)
      return
    }
    this.element.showModal()
    this.shownAt = Date.now()
  }

  disconnect() {
    clearTimeout(this.openTimer)
    this.element.removeEventListener("close", this.onClose)
  }

  next() {
    if (this.index >= this.slideTargets.length - 1) return this.finish()
    this.show(this.index + 1)
  }

  prev() {
    if (this.index > 0) this.show(this.index - 1)
  }

  go(event) {
    this.show(Number(event.params.index))
  }

  show(index) {
    this.index = index
    this.trackTarget.style.transform = `translateX(-${index * 100}%)`
    this.slideTargets.forEach((s, i) => {
      s.classList.toggle("is-active", i === index)
      s.setAttribute("aria-hidden", String(i !== index))
    })
    this.dotTargets.forEach((d, i) => d.classList.toggle("is-active", i === index))
    const last = index === this.slideTargets.length - 1
    this.nextTarget.textContent = last ? "Got it" : "Next"
    this.backTarget.hidden = index === 0
  }

  finish() {
    this.markSeen()
    this.element.classList.add("is-leaving")
    setTimeout(() => { if (this.element.open) this.element.close() }, 220)
  }

  markSeen() {
    if (this.marked) return
    this.marked = true
    const token = document.querySelector("meta[name=csrf-token]")?.content || ""
    fetch(this.seenUrlValue, { method: "POST", credentials: "same-origin", keepalive: true, headers: { "X-CSRF-Token": token } })
  }

  bindSwipe() {
    let startX = null
    this.element.addEventListener("touchstart", (e) => { startX = e.touches[0].clientX }, { passive: true })
    this.element.addEventListener("touchend", (e) => {
      if (startX === null) return
      const dx = e.changedTouches[0].clientX - startX
      startX = null
      if (Math.abs(dx) < 45) return
      dx < 0 ? this.next() : this.prev()
    }, { passive: true })
  }
}
