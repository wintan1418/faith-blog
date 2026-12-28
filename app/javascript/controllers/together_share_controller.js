import { Controller } from "@hotwired/stimulus"

// "Share my card" on /together: the day's picture (share/together_card.js,
// loaded on demand) through the phone's share sheet with the invitation and
// the sharer's link; where files can't be shared it saves the picture and
// copies the words. WhatsApp, X and Copy link share the words and link only.
let cardModule
const loadCard = () => (cardModule ||= import("../share/together_card").catch((error) => { cardModule = null; throw error }))

export default class extends Controller {
  static values = { card: Object }
  static targets = ["status"]

  async open(event) {
    event?.preventDefault()
    const { text } = this.cardValue
    let canvas
    try {
      const { renderTogetherCard, loadCardFonts } = await loadCard()
      await loadCardFonts()
      canvas = renderTogetherCard(this.cardValue)
    } catch {
      return this.copyText(text, "Couldn't draw the picture here, so we copied your invitation instead.")
    }
    try {
      if (window.BrethreignNative?.shareImage) return window.BrethreignNative.shareImage(canvas.toDataURL("image/png"), text)
      const file = new File([await this.blob(canvas)], `21-days-together-day-${this.cardValue.day}.png`, { type: "image/png" })
      if (this.canShareFiles(file)) {
        await navigator.share({ files: [file], text, title: "21 Days Together" })
        return this.say("Shared. Thank you for bringing someone along.")
      }
      this.save(file)
      await this.copyText(text, "Card saved to your downloads, and your invitation is copied. Post them together.")
    } catch (error) {
      if (error?.name === "AbortError") return
      this.say("Couldn't open the share sheet. Try WhatsApp, X or Copy link below.")
    }
  }

  // Before 1 January: share the words and the link, no picture yet.
  async invite(event) {
    event?.preventDefault()
    const { text, link } = this.cardValue
    try {
      if (window.BrethreignNative?.share) return window.BrethreignNative.share(text, "21 Days Together")
      if (navigator.share) return await navigator.share({ title: "21 Days Together", text })
      await this.copyText(text, "Invitation copied. Paste it to a friend.")
    } catch (error) {
      if (error?.name !== "AbortError") this.say(`Copy your link instead: ${link}`)
    }
  }

  whatsapp(event) {
    event?.preventDefault()
    this.openWindow(`https://wa.me/?text=${encodeURIComponent(this.cardValue.text)}`)
  }

  x(event) {
    event?.preventDefault()
    const { text } = this.cardValue
    this.openWindow(`https://x.com/intent/post?text=${encodeURIComponent(text)}`)
  }

  async copy(event) {
    event?.preventDefault()
    await this.copyText(this.cardValue.link, "Link copied. Anyone who joins through it starts with you.")
  }

  // ── helpers ──

  openWindow(url) {
    // ("noopener" would make window.open return null even when it worked.)
    const win = window.open(url, "_blank")
    if (win) win.opener = null
    else window.location.href = url
  }

  async copyText(value, message) {
    try {
      await navigator.clipboard.writeText(value)
      this.say(message)
    } catch {
      this.say(`Copy this: ${value}`)
    }
  }

  canShareFiles(file) {
    if (!navigator.share || !navigator.canShare) return false
    try { return navigator.canShare({ files: [file] }) } catch { return false }
  }

  blob(canvas) {
    return new Promise((resolve, reject) => canvas.toBlob((b) => (b ? resolve(b) : reject(new Error("no image"))), "image/png"))
  }

  save(file) {
    const url = URL.createObjectURL(file)
    const a = document.createElement("a")
    a.href = url
    a.download = file.name
    document.body.append(a)
    a.click()
    a.remove()
    setTimeout(() => URL.revokeObjectURL(url), 4000)
  }

  say(message) {
    if (!this.hasStatusTarget) return
    this.statusTarget.textContent = message
    this.statusTarget.hidden = false
  }
}
