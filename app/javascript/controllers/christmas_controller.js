import { Controller } from "@hotwired/stimulus"
import { copyText } from "../copy_text"

// /christmas (Christmas 2026): play the song of the day (the YouTube player is
// only loaded when someone taps play, so the page stays light on data), share
// today's card as a picture (share/christmas_card.js, on demand), and copy the
// link. Remove after the season.
let cardModule
const loadCard = () => (cardModule ||= import("../share/christmas_card").catch((error) => { cardModule = null; throw error }))

export default class extends Controller {
  static targets = [ "player", "status" ]
  static values = { card: Object, embed: String, link: String }

  play(event) {
    event?.preventDefault()
    if (!this.hasPlayerTarget || !this.embedValue) return
    const frame = document.createElement("iframe")
    frame.src = `${this.embedValue}&autoplay=1`
    frame.title = "Song of the day"
    frame.allow = "autoplay; encrypted-media; picture-in-picture; fullscreen"
    frame.allowFullscreen = true
    frame.setAttribute("loading", "lazy")
    frame.className = "xm-frame"
    this.playerTarget.replaceChildren(frame)
    this.playerTarget.classList.add("is-playing")
  }

  async shareCard(event) {
    event?.preventDefault()
    try {
      const { openChristmasCard } = await loadCard()
      openChristmasCard(this.cardValue)
    } catch {
      this.say("Couldn't open the picture maker. Please try again.")
    }
  }

  async copyLink(event) {
    event?.preventDefault()
    this.say(await copyText(this.linkValue) ? "Link copied" : "Couldn't copy. Press and hold the link to copy it.")
  }

  say(message) {
    if (!this.hasStatusTarget) return
    this.statusTarget.textContent = message
    clearTimeout(this.timer)
    this.timer = setTimeout(() => { this.statusTarget.textContent = "" }, 3000)
  }

  disconnect() { clearTimeout(this.timer) }
}
