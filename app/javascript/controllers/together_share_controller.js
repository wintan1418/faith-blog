import { Controller } from "@hotwired/stimulus"

// "Share my card" on /together. For now it shares the day's invitation as
// text with the member's invite link (native share sheet, else the clipboard).
// The `card` value carries everything the picture card will need: day,
// title, share line, days done, streak, name, username and link.
export default class extends Controller {
  static values = { card: Object }
  static targets = ["status"]

  async open(event) {
    event?.preventDefault()
    const { text, link } = this.cardValue
    try {
      if (window.BrethreignNative?.share) {
        window.BrethreignNative.share(text, "21 Days Together")
      } else if (navigator.share) {
        await navigator.share({ title: "21 Days Together", text, url: link })
      } else {
        await navigator.clipboard.writeText(text)
        this.say("Copied. Paste it on WhatsApp, Instagram or anywhere.")
      }
    } catch (error) {
      if (error?.name === "AbortError") return
      this.say("Couldn't share here. Copy your link instead: " + link)
    }
  }

  say(message) {
    if (this.hasStatusTarget) {
      this.statusTarget.textContent = message
      this.statusTarget.hidden = false
    }
  }
}
