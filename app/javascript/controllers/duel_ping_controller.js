import { Controller } from "@hotwired/stimulus"

// A live "who wants a match?" ping (quiz_duels/_ping). The broadcast goes to
// everyone, so the page decides: never show your own ping, never show one
// while you're already in a match, and drop it when it times out.
export default class extends Controller {
  static values = { host: Number, expires: String }

  connect() {
    const me = Number(document.getElementById("duel-pings")?.dataset.me)
    const inMatch = document.querySelector("[data-controller~='quiz-duel'], [data-controller~='fellowship']")
    const left = new Date(this.expiresValue).getTime() - Date.now()
    if (me === this.hostValue || inMatch || !(left > 0)) {
      this.element.remove()
      return
    }
    this.timer = setTimeout(() => this.element.remove(), left)
  }

  disconnect() {
    clearTimeout(this.timer)
  }

  dismiss() {
    this.element.remove()
  }
}
