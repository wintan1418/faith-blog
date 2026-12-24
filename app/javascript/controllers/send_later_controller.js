import { Controller } from "@hotwired/stimulus"

// Send later, on the chat composer form.
// - At night for the other person, a soft note appears once you start typing,
//   offering to send at 8 am their time. It never blocks Send.
// - "Send later" in the + menu (or "Pick another time") opens a time picker.
// Dismissing the note hides it for this chat for 12 hours; "Don't remind me"
// turns it off for that person on this device.
const QUIET_FOR = 12 * 60 * 60 * 1000

export function toLocalInput(date) {
  const pad = (n) => String(n).padStart(2, "0")
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}T${pad(date.getHours())}:${pad(date.getMinutes())}`
}

export default class extends Controller {
  static targets = ["nudge", "mine", "picker", "when", "iso"]
  static values = { key: String, person: String }

  connect() {
    if (this.hasMineTarget) {
      const at = new Date(this.mineTarget.dataset.iso)
      const time = at.toLocaleTimeString("en-US", { hour: "numeric", minute: "2-digit", hour12: true }).toLowerCase()
      this.mineTarget.textContent = `That is ${time} for you.`
    }
  }

  typed(event) {
    if (!this.hasNudgeTarget || !this.nudgeTarget.hidden) return
    if (!event.target.matches("textarea") || !event.target.value.trim()) return
    if (!this.nudgeTarget.classList.contains("is-night") || this.quiet()) return

    this.nudgeTarget.hidden = false
  }

  dismiss() {
    this.store(`brSendLater:${this.keyValue}`, String(Date.now()))
    if (this.hasNudgeTarget) this.nudgeTarget.hidden = true
  }

  // "Send now" on the note: hide it and send the normal way.
  sendNow() {
    this.dismiss()
    this.element.requestSubmit()
  }

  mute() {
    this.store(`brSendLaterMute:${this.personValue}`, "1")
    if (this.hasNudgeTarget) this.nudgeTarget.hidden = true
  }

  openPicker() {
    if (!this.hasPickerTarget) return
    const suggested = this.hasMineTarget ? new Date(this.mineTarget.dataset.iso) : new Date(Date.now() + 60 * 60 * 1000)
    if (!this.whenTarget.value) this.whenTarget.value = toLocalInput(suggested)
    this.whenTarget.min = toLocalInput(new Date())
    this.pickerTarget.hidden = false
    this.whenTarget.focus()
  }

  closePicker() {
    this.pickerTarget.hidden = true
    this.isoTarget.disabled = true
  }

  // Before the picker's Schedule submits: the chosen time in this device's zone, as ISO.
  fill(event) {
    const at = new Date(this.whenTarget.value)
    if (!this.whenTarget.value || Number.isNaN(at.getTime())) {
      event.preventDefault()
      this.whenTarget.focus()
      return
    }
    this.isoTarget.value = at.toISOString()
    this.isoTarget.disabled = false
  }

  quiet() {
    if (this.read(`brSendLaterMute:${this.personValue}`)) return true
    const dismissed = Number(this.read(`brSendLater:${this.keyValue}`) || 0)
    return Date.now() - dismissed < QUIET_FOR
  }

  read(key) {
    try { return localStorage.getItem(key) } catch { return null }
  }

  store(key, value) {
    try { localStorage.setItem(key, value) } catch { /* private mode */ }
  }
}
