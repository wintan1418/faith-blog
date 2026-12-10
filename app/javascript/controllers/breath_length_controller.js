import { Controller } from "@hotwired/stimulus"

// Short breath, Card breath or Long breath, in the composer (Breath mode only).
//   Short: no title, a live count up to the limit; over it, Breathe is held
//          back with a nudge to switch to Long.
//   Card:  a Short breath shown on a designed card (post[card]).
//   Long:  a title and a roomier editor, no limit.
// The choice goes to post[long_form] and post[card]; the server also marks
// anything over the limit as long (and so not a card), whatever this says.
export default class extends Controller {
  static targets = [ "option", "field", "cardField", "count" ]
  static values = { limit: { type: Number, default: 500 } }

  connect() {
    this.onChange = () => this.update()
    this.element.addEventListener("trix-change", this.onChange)
    this.element.addEventListener("trix-initialize", this.onChange)
    this.card = this.hasCardFieldTarget && this.cardFieldTarget.value === "true"
    this.setLong(this.fieldTarget.value === "true", { clearTitle: false })
  }

  disconnect() {
    this.element.removeEventListener("trix-change", this.onChange)
    this.element.removeEventListener("trix-initialize", this.onChange)
  }

  choose(event) {
    event.preventDefault()
    this.card = event.currentTarget.dataset.card === "true"
    this.setLong(event.currentTarget.dataset.long === "true", { clearTitle: true })
    if (this.long) this.element.querySelector(".eg-cmp-title")?.focus()
    else this.element.querySelector("trix-editor")?.focus()
  }

  modeChanged() { this.update() }

  setLong(long, { clearTitle }) {
    this.long = long
    this.fieldTarget.value = long ? "true" : "false"
    if (long) this.card = false
    if (this.hasCardFieldTarget) this.cardFieldTarget.value = this.card ? "true" : "false"
    this.element.classList.toggle("is-card", !!this.card)
    this.optionTargets.forEach((opt) => {
      const on = (opt.dataset.long === "true") === long && (opt.dataset.card === "true") === !!this.card
      opt.classList.toggle("is-active", on)
      opt.setAttribute("aria-checked", on ? "true" : "false")
    })
    this.element.classList.toggle("is-long", long)
    const title = this.element.querySelector(".eg-cmp-title")
    if (title) {
      if (!long && clearTitle && this.isBreath()) title.value = ""
      if (this.isBreath()) title.placeholder = long ? "Give it a title" : (title.dataset.titleBreath || "Add a title (optional)")
    }
    this.update()
  }

  isBreath() { return (this.element.dataset.mode || "breath") === "breath" }

  length() {
    const editor = this.element.querySelector("trix-editor")?.editor
    return editor ? editor.getDocument().toString().trim().length : 0
  }

  update() {
    const short = this.isBreath() && !this.long
    const used = this.length()
    const over = short && used > this.limitValue
    this.element.classList.toggle("is-over-short", over)

    if (this.hasCountTarget) {
      this.countTarget.hidden = !short || used < this.limitValue * 0.6
      this.countTarget.textContent = over
        ? `${used} / ${this.limitValue}: too long for a short breath. Switch to Long breath to post it.`
        : `${used} / ${this.limitValue}`
    }
    this.element.querySelectorAll("[data-composer-mode-target~='submit']").forEach((btn) => {
      if (over) { btn.disabled = true; btn.dataset.heldByLength = "1" }
      else if (btn.dataset.heldByLength) { btn.disabled = false; delete btn.dataset.heldByLength }
    })
  }
}
