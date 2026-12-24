import { Controller } from "@hotwired/stimulus"

// Keeps a member's local time current without reloading: rewrites the time
// every minute and switches the night look (10 pm to 7 am their time).
export default class extends Controller {
  static targets = ["time"]
  static values = { zone: String }

  connect() {
    this.tick()
    // Line up with the start of the next minute, then every minute.
    const wait = 60000 - (Date.now() % 60000)
    this.timeout = setTimeout(() => {
      this.tick()
      this.interval = setInterval(() => this.tick(), 60000)
    }, wait)
  }

  disconnect() {
    clearTimeout(this.timeout)
    clearInterval(this.interval)
  }

  tick() {
    let parts
    try {
      parts = new Intl.DateTimeFormat("en-US", {
        timeZone: this.zoneValue, hour: "numeric", minute: "2-digit", hourCycle: "h12"
      }).formatToParts(new Date())
    } catch {
      return
    }
    const get = (type) => parts.find((p) => p.type === type)?.value
    const hour = Number(get("hour")) % 12 + (get("dayPeriod") === "PM" ? 12 : 0)
    const text = `${Number(get("hour"))}:${get("minute")} ${get("dayPeriod").toLowerCase()}`

    this.timeTargets.forEach((el) => { el.textContent = text })
    this.element.classList.toggle("is-night", hour >= 22 || hour < 7)
  }
}
