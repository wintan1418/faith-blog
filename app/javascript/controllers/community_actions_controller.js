import { Controller } from "@hotwired/stimulus"

// What every message in a community shares, so each message carries buttons
// rather than forms of its own (a long channel used to hold hundreds of
// forms, which made phones stutter):
//
// - act:  a message's save / pin / must-read / remove button fills in the one
//         shared form and sends it (asking first when the button says so).
// - pick: the smile under a message opens the one emoji picker beside it.
// - started: a reaction shows the moment it is tapped; the server's answer
//         then redraws the bar with the true counts.
export default class extends Controller {
  static targets = ["picker", "pickerForm", "actForm", "method"]

  // The picker lives on <body> while the page is open: inside the workspace
  // its "fixed" position would be measured from the workspace, not the screen.
  connect() {
    document.querySelectorAll("body > .cth-picker-pop").forEach((stale) => stale.remove())
    this.pop = this.pickerTarget
    this.popForm = this.pickerFormTarget
    this.onPick = (event) => this.started(event)
    this.popForm.addEventListener("turbo:submit-start", this.onPick)
    document.body.append(this.pop)
  }

  disconnect() {
    this.close()
    this.popForm.removeEventListener("turbo:submit-start", this.onPick)
    this.pop.remove()
  }

  act(event) {
    const button = event.currentTarget
    const form = this.actFormTarget
    form.action = button.dataset.url
    this.methodTarget.value = button.dataset.method || "post"
    if (button.dataset.confirm) form.dataset.turboConfirm = button.dataset.confirm
    else delete form.dataset.turboConfirm
    if (button.dataset.stream) form.dataset.turboStream = "true"
    else delete form.dataset.turboStream
    form.requestSubmit()
  }

  pick(event) {
    event.stopPropagation()
    const button = event.currentTarget
    if (this.opener === button && !this.pop.hidden) return this.close()
    this.opener = button
    this.popForm.action = button.dataset.url
    this.bar = button.closest(".cth-reactions")

    const pop = this.pop
    pop.hidden = false
    // Beside the smile, kept on screen: above it when there's no room below.
    const at = button.getBoundingClientRect()
    const box = pop.getBoundingClientRect()
    const below = at.bottom + 6 + box.height < window.innerHeight
    pop.style.setProperty("--pick-top", Math.max(8, below ? at.bottom + 6 : at.top - 6 - box.height) + "px")
    pop.style.setProperty("--pick-left", Math.min(Math.max(8, at.left), window.innerWidth - box.width - 8) + "px")
    button.setAttribute("aria-expanded", "true")
    pop.querySelector(".cth-pick")?.focus({ preventScroll: true })

    this.away = (e) => { if (!pop.contains(e.target)) this.close() }
    this.moved = () => this.close()
    document.addEventListener("pointerdown", this.away, true)
    window.addEventListener("resize", this.moved)
    this.element.querySelector(".csl-scroll")?.addEventListener("scroll", this.moved, { passive: true })
  }

  close() {
    if (!this.pop || this.pop.hidden) return
    this.pop.hidden = true
    this.opener?.setAttribute("aria-expanded", "false")
    document.removeEventListener("pointerdown", this.away, true)
    window.removeEventListener("resize", this.moved)
    this.element.querySelector(".csl-scroll")?.removeEventListener("scroll", this.moved)
  }

  // On a touch screen a message's tools (save, pin, remove) come up when
  // the message is tapped, and go when anything else is.
  touch(event) {
    if (!window.matchMedia("(hover: none)").matches) return
    const message = event.target.closest(".csl-msg")
    const onControl = event.target.closest("a, button, summary, input, textarea, select, label, details[open] > :not(summary), .csl-msg-tools")
    if (message && onControl) return
    this.element.querySelectorAll(".csl-msg.is-picked").forEach((m) => { if (m !== message) m.classList.remove("is-picked") })
    if (message) message.classList.toggle("is-picked")
  }

  // A reaction is on its way: show it now.
  started(event) {
    const form = event.target
    if (form === this.popForm) {
      const emoji = event.detail?.formSubmission?.submitter?.value
      if (emoji && this.bar) this.toggle(this.bar, emoji)
      this.close()
    } else if (form.matches?.(".cth-react-form")) {
      const emoji = form.querySelector(".cth-chip-emoji")?.textContent
      if (emoji) this.toggle(form.closest(".cth-reactions"), emoji)
    }
  }

  toggle(bar, emoji) {
    const chip = Array.from(bar.querySelectorAll(".cth-chip")).find((c) => c.querySelector(".cth-chip-emoji")?.textContent === emoji)
    if (chip) {
      const count = chip.querySelector(".cth-chip-count")
      const mine = chip.classList.toggle("is-mine")
      const n = Number(count.textContent) + (mine ? 1 : -1)
      if (n <= 0) chip.closest("form")?.remove() ?? chip.remove()
      else count.textContent = n
    } else {
      const fresh = document.createElement("span")
      fresh.className = "cth-chip is-mine is-arriving"
      fresh.innerHTML = '<span class="cth-chip-emoji"></span><span class="cth-chip-count">1</span>'
      fresh.firstChild.textContent = emoji
      bar.querySelector(".cth-add")?.before(fresh)
    }
  }
}
