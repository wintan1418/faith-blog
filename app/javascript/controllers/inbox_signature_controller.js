import { Controller } from "@hotwired/stimulus"

// The inbox's signature touches (inbox_signature.css):
// - Dayspring: the page knows the viewer's time of day (dawn, day, dusk,
//   night). The headers show that sky, with the sun or moon where it is
//   right now, and the chat's light follows it.
// - The greeting above "Messages" follows the same hour.
// - A message that arrives while the chat is open rises in, softly lit.
//   Ones already there when the page loads, and older ones loaded above,
//   never animate.
// - "Start with peace": an opening line, one tap into the message box.
export default class extends Controller {
  static targets = ["greeting"]
  static values = { name: String }

  connect() {
    this.applyDaypart()
    this.timer = setInterval(() => this.applyDaypart(), 10 * 60 * 1000)
    this.watchArrivals()
  }

  disconnect() {
    clearInterval(this.timer)
    this.observer?.disconnect()
  }

  applyDaypart() {
    const hour = new Date().getHours()
    const part = hour >= 5 && hour < 8 ? "dawn" : hour >= 8 && hour < 17 ? "day" : hour >= 17 && hour < 20 ? "dusk" : "night"
    this.element.dataset.daypart = part
    this.placeOrb()
    if (!this.hasGreetingTarget) return

    const hello = hour < 5 ? "Peace tonight" : hour < 12 ? "Good morning" : hour < 17 ? "Good afternoon" : hour < 21 ? "Good evening" : "Peace tonight"
    this.greetingTarget.textContent = this.nameValue ? `${hello}, ${this.nameValue}` : hello
  }

  // The sun crosses the sky from 6am to 6pm, the moon from 6pm to 6am, each
  // along an arc: low at the edges, highest at noon (or midnight).
  placeOrb() {
    const now = new Date()
    const hours = now.getHours() + now.getMinutes() / 60
    const sun = hours >= 6 && hours < 18
    const progress = sun ? (hours - 6) / 12 : ((hours + 6) % 24) / 12
    const x = 8 + progress * 84
    const y = 78 - Math.sin(Math.PI * progress) * 56
    this.element.dataset.orb = sun ? "sun" : "moon"
    this.element.style.setProperty("--ib-orb-x", `${x.toFixed(1)}%`)
    this.element.style.setProperty("--ib-orb-y", `${y.toFixed(1)}%`)
  }

  watchArrivals() {
    const list = this.element.querySelector("#messages")
    if (!list) return

    this.observer = new MutationObserver((mutations) => {
      for (const mutation of mutations) {
        for (const node of mutation.addedNodes) {
          // Only the newest message at the bottom, never history loaded above.
          if (!(node instanceof HTMLElement) || !node.classList.contains("msg-item")) continue
          if (node !== list.lastElementChild) continue

          node.classList.add("is-arriving")
          node.addEventListener("animationend", () => node.classList.remove("is-arriving"), { once: true })
        }
      }
    })
    this.observer.observe(list, { childList: true })
  }

  // A "Start with peace" chip: put its words in the message box, ready to send or change.
  start(event) {
    const input = this.element.querySelector(".msg-compose-input")
    if (!input) return

    input.value = event.params.text
    input.dispatchEvent(new Event("input", { bubbles: true }))
    input.focus()
    input.setSelectionRange(input.value.length, input.value.length)
  }
}
