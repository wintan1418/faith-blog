import { Controller } from "@hotwired/stimulus"

// "Share my card" on /grateful: today's thanks as a designed picture
// (share/grateful_card.js, loaded on demand) with a QR code to the challenge
// and the sharer's invite. Opens by itself right after posting.
let cardModule
const loadCard = () => (cardModule ||= import("../share/grateful_card").catch((error) => { cardModule = null; throw error }))

export default class extends Controller {
  static values = { card: Object, auto: Boolean }

  connect() {
    if (this.autoValue) {
      this.autoValue = false
      const url = new URL(window.location.href)
      url.searchParams.delete("posted")
      window.history.replaceState(window.history.state, "", url)
      setTimeout(() => this.open(), 400)
    }
  }

  async open(event) {
    event?.preventDefault()
    try {
      const { openGratefulCard } = await loadCard()
      openGratefulCard(this.cardValue)
    } catch {
      this.element.querySelector("[data-grateful-share-error]")?.removeAttribute("hidden")
    }
  }
}
