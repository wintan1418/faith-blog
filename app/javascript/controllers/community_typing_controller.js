import { Controller } from "@hotwired/stimulus"
import consumer from "../channels/consumer"

// "Sarah is typing…" above the message box. People looking at the same
// channel see each other typing. A ping goes out at most every two seconds
// while you type; a name is dropped three seconds after its last ping.
export default class extends Controller {
  static targets = ["line"]
  static values = { community: String, channel: String, me: Number }

  connect() {
    this.people = new Map()
    this.lastPing = 0
    this.subscription = consumer.subscriptions.create(
      { channel: "CommunityTypingChannel", community: this.communityValue, room: this.channelValue },
      { received: (data) => this.received(data) }
    )
  }

  disconnect() {
    this.people.forEach((timer) => clearTimeout(timer))
    if (this.subscription) consumer.subscriptions.remove(this.subscription)
  }

  typed(event) {
    if (!event.target.matches("textarea")) return
    const now = Date.now()
    if (now - this.lastPing < 2000) return
    this.lastPing = now
    this.subscription?.perform("typing", { typing: true })
  }

  received(data) {
    if (Number(data.user_id) === this.meValue) return
    clearTimeout(this.people.get(data.name))
    if (data.typing) this.people.set(data.name, setTimeout(() => { this.people.delete(data.name); this.draw() }, 3000))
    else this.people.delete(data.name)
    this.draw()
  }

  draw() {
    const names = Array.from(this.people.keys())
    this.lineTarget.textContent = names.length === 0 ? ""
      : names.length === 1 ? `${names[0]} is typing…`
      : names.length === 2 ? `${names[0]} and ${names[1]} are typing…`
      : "Several people are typing…"
  }
}
