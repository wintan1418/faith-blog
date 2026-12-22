import { Controller } from "@hotwired/stimulus"
import { rememberDismissal } from "../remember_dismissal"

// A one-time walkthrough of the redesigned composer (posts/_composer_tour).
// Starts the first time the composer's dock is on screen (the pop-up or
// /posts/new), dims everything except the spot each step talks about, and
// opens the ✨ / More trays on their steps so people see what's inside.
// Remembered on the account as soon as it shows; Skip or Escape ends it.
export default class extends Controller {
  static targets = ["hole", "bubble", "title", "text", "count", "nextBtn", "steps"]
  static values = { key: String }

  connect() {
    this.form = this.element.closest("form")
    this.steps = [...this.stepsTarget.content.querySelectorAll("i")].map(i => ({ ...i.dataset }))
    this.index = -1
    this.place = () => this.position()
    this.onKey = (event) => {
      if (event.key !== "Escape") return
      event.preventDefault()
      event.stopPropagation()
      this.finish()
    }
    const dock = this.form?.querySelector(".eg-dock")
    if (!dock || !("IntersectionObserver" in window)) return
    this.watch = new IntersectionObserver((entries) => {
      if (entries.some(e => e.isIntersecting && e.boundingClientRect.height > 0)) {
        this.watch.disconnect()
        this.timer = setTimeout(() => this.start(), 450)
      }
    })
    this.watch.observe(dock)
  }

  disconnect() {
    this.watch?.disconnect()
    clearTimeout(this.timer)
    this.unlisten()
  }

  start() {
    if (!this.element.isConnected || this.index >= 0) return
    rememberDismissal(this.keyValue)
    this.element.hidden = false
    document.addEventListener("keydown", this.onKey, true)
    window.addEventListener("resize", this.place)
    this.form.addEventListener("scroll", this.place, true)
    this.show(0)
  }

  next() {
    if (this.index >= this.steps.length - 1) this.finish()
    else this.show(this.index + 1)
  }

  finish() {
    this.setTray(null)
    this.unlisten()
    this.element.classList.add("is-leaving")
    setTimeout(() => this.element.remove(), 220)
  }

  unlisten() {
    document.removeEventListener("keydown", this.onKey, true)
    window.removeEventListener("resize", this.place)
    this.form?.removeEventListener("scroll", this.place, true)
  }

  show(index) {
    this.index = index
    const step = this.steps[index]
    const last = index === this.steps.length - 1
    this.countTarget.textContent = `${index + 1} of ${this.steps.length}`
    this.titleTarget.textContent = step.title
    this.textTarget.textContent = step.text
    this.nextBtnTarget.textContent = last ? "Got it" : "Next"
    this.setTray(step.tray || null)
    this.bubbleTarget.classList.remove("is-in")
    requestAnimationFrame(() => requestAnimationFrame(() => {
      this.position()
      this.bubbleTarget.classList.add("is-in")
      this.nextBtnTarget.focus({ preventScroll: true })
    }))
  }

  // Opens the named tray in the dock (or closes any open one).
  setTray(name) {
    if (!this.form) return
    this.form.querySelectorAll("[data-composer-dock-target~='toggle']").forEach((button) => {
      const open = button.getAttribute("aria-expanded") === "true"
      if ((button.dataset.tray === name) !== open) button.click()
    })
  }

  position() {
    const step = this.steps[this.index]
    const target = step && this.form?.querySelector(step.target)
    if (!target) return
    let rect = target.getBoundingClientRect()
    if (step.tray) {
      const tray = this.form.querySelector(`[data-composer-dock-target~='tray'][data-tray='${step.tray}']`)
      if (tray && !tray.hidden) rect = union(rect, tray.getBoundingClientRect())
    }
    // The overlay is fixed, but a transformed ancestor (the dialog) moves its
    // origin: measure where it really sits and work from there.
    const box = this.element.getBoundingClientRect()
    const pad = 6
    const hole = {
      left: rect.left - box.left - pad, top: rect.top - box.top - pad,
      width: rect.width + pad * 2, height: rect.height + pad * 2
    }
    Object.assign(this.holeTarget.style, {
      left: `${hole.left}px`, top: `${hole.top}px`, width: `${hole.width}px`, height: `${hole.height}px`
    })

    const bubble = this.bubbleTarget
    const width = Math.min(320, box.width - 32)
    bubble.style.width = `${width}px`
    const height = bubble.offsetHeight
    const left = Math.max(16, Math.min(hole.left + hole.width / 2 - width / 2, box.width - width - 16))
    let top
    if (hole.top - height - 14 >= 12) { top = hole.top - height - 14; bubble.dataset.side = "above" }
    else if (hole.top + hole.height + 14 + height <= box.height - 12) { top = hole.top + hole.height + 14; bubble.dataset.side = "below" }
    else { top = 12; bubble.dataset.side = "none" }
    bubble.style.left = `${left}px`
    bubble.style.top = `${top}px`
    const arrow = Math.max(18, Math.min(hole.left + hole.width / 2 - left, width - 18))
    bubble.style.setProperty("--ct-arrow", `${arrow}px`)
  }
}

function union(a, b) {
  const left = Math.min(a.left, b.left), top = Math.min(a.top, b.top)
  const right = Math.max(a.right, b.right), bottom = Math.max(a.bottom, b.bottom)
  return { left, top, width: right - left, height: bottom - top, right, bottom }
}
