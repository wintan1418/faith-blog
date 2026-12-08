import { Controller } from "@hotwired/stimulus"

// Admin → Outreach share panel: copy the tracked link or a ready message,
// open the phone's share sheet, or share the one-pager image (phones that
// can share files; others download it).
export default class extends Controller {
  static targets = [ "status" ]
  static values = { url: String, text: String, linkedin: String, image: String }

  copyLink() { this.copy(this.urlValue, "Link copied") }
  copyMessage() { this.copy(this.textValue, "Message copied. Paste it anywhere.") }
  copyLinkedin() { this.copy(this.linkedinValue, "LinkedIn message copied") }

  async share() {
    if (navigator.share) {
      try { await navigator.share({ title: "Start your community on Brethreign", text: this.textValue }); return }
      catch (error) { if (error?.name === "AbortError") return }
    }
    this.copy(this.textValue, "Sharing isn't available here, so the message was copied instead.")
  }

  async shareImage() {
    try {
      const blob = await (await fetch(this.imageValue)).blob()
      const file = new File([ blob ], "Brethreign-Bring-Your-Community.jpg", { type: blob.type || "image/jpeg" })
      if (navigator.canShare?.({ files: [ file ] })) {
        await navigator.share({ files: [ file ], text: this.textValue })
        return
      }
    } catch (error) {
      if (error?.name === "AbortError") return
    }
    const a = document.createElement("a")
    a.href = this.imageValue
    a.download = "Brethreign-Bring-Your-Community.jpg"
    a.click()
    this.say("Downloading the one-pager")
  }

  async copy(text, done) {
    try {
      await navigator.clipboard.writeText(text)
      this.say(done)
    } catch (_) {
      window.prompt?.("Copy this:", text)
    }
  }

  say(message) {
    if (!this.hasStatusTarget) return
    this.statusTarget.textContent = message
    clearTimeout(this.timer)
    this.timer = setTimeout(() => { this.statusTarget.textContent = "" }, 3000)
  }
}
