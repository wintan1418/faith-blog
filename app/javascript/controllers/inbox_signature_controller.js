import { Controller } from "@hotwired/stimulus"

// The inbox's signature touches (inbox_signature.css):
// - The greeting above "Messages" follows the viewer's time of day
//   (data-daypart is kept on the page for styles that want it).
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
    if (!this.hasGreetingTarget) return

    const hello = hour < 5 ? "Peace tonight" : hour < 12 ? "Good morning" : hour < 17 ? "Good afternoon" : hour < 21 ? "Good evening" : "Peace tonight"
    this.greetingTarget.textContent = this.nameValue ? `${hello}, ${this.nameValue}` : hello
  }

  watchArrivals() {
    const list = this.element.querySelector("#messages")
    if (!list) return

    this.observer = new MutationObserver((mutations) => {
      // A message replaced in place (a reaction, an edit) isn't a new arrival.
      const replaced = new Set(mutations.flatMap((m) => Array.from(m.removedNodes)).map((n) => n.id).filter(Boolean))
      for (const mutation of mutations) {
        for (const node of mutation.addedNodes) {
          // Only the newest message at the bottom, never history loaded above.
          if (!(node instanceof HTMLElement) || !node.classList.contains("msg-item")) continue
          if (node !== list.lastElementChild || replaced.has(node.id)) continue

          node.classList.add("is-arriving")
          // Its own animation only: animationend bubbles up from the bubble's glow
          // and the menu's fade, which would cut the arrival short.
          const done = (e) => {
            if (e.target !== node) return
            node.classList.remove("is-arriving")
            node.removeEventListener("animationend", done)
          }
          node.addEventListener("animationend", done)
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
