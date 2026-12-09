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

  // "Share to my Status": draw today's card (story size) and send it with the
  // form, so the status is the card picture with the song on it. If drawing
  // fails, the form is sent as is and the server makes a text status.
  async shareStatus(event) {
    const form = event.target
    if (form.dataset.sending) return
    event.preventDefault()
    form.dataset.sending = "1"
    const button = form.querySelector("button")
    if (button) button.disabled = true
    this.say("Putting today's card on your Status…")
    let image = null
    try {
      const { renderChristmasCard } = await loadCard()
      const canvas = renderChristmasCard(this.cardValue, { format: "story", theme: "light" })
      image = await new Promise(resolve => canvas.toBlob(resolve, "image/png"))
    } catch (_) { image = null }
    const body = new FormData(form)
    if (image) body.append("image", image, "christmas-card.png")
    let result = null
    try {
      const response = await fetch(form.action, {
        method: "POST", body, credentials: "same-origin",
        headers: { Accept: "application/json", "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content || "" }
      })
      result = await response.json().catch(() => null)
    } catch (_) { result = null }
    if (result?.ok && result.url) {
      this.say(result.message || "Shared to your Status ✓")
      const go = result.url + (result.url.includes("?") ? "&" : "?") + "shared=" + encodeURIComponent(result.message || "")
      window.Turbo ? window.Turbo.visit(go) : (location.href = go)
      return
    }
    // Never silent: say why it didn't work.
    this.say(result?.error || "Couldn't post your status. Check your connection and try again.", 6000)
    delete form.dataset.sending
    if (button) button.disabled = false
  }

  async copyLink(event) {
    event?.preventDefault()
    this.say(await copyText(this.linkValue) ? "Link copied" : "Couldn't copy. Press and hold the link to copy it.")
  }

  say(message, ms = 3000) {
    if (!this.hasStatusTarget) return
    this.statusTarget.textContent = message
    clearTimeout(this.timer)
    this.timer = setTimeout(() => { this.statusTarget.textContent = "" }, ms)
  }

  disconnect() { clearTimeout(this.timer) }
}
