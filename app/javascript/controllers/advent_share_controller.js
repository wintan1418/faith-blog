import { Controller } from "@hotwired/stimulus"

// "Share as a picture" on /advent: today's door as a designed card
// (share/advent_card.js, loaded on demand) with a QR code that brings the
// people it's shared with to the door on Brethreign.
let cardModule
const loadCard = () => (cardModule ||= import("../share/advent_card").catch((error) => { cardModule = null; throw error }))

export default class extends Controller {
  static values = { card: Object }

  async open(event) {
    event?.preventDefault()
    try {
      const { openAdventCard } = await loadCard()
      openAdventCard(this.cardValue)
    } catch {
      this.element.querySelector("[data-advent-share-error]")?.removeAttribute("hidden")
    }
  }
}
