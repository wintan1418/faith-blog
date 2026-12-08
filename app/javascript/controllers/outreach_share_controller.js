import { Controller } from "@hotwired/stimulus"
import { copyText } from "../copy_text"

// Admin → Outreach share panel: copy the tracked link or a ready message,
// open the phone's share sheet, or share the one-pager image.
// Works on the web and inside the iPhone/Android apps: copying goes through
// the shared copyText helper (app bridge, clipboard, hidden textarea) and
// never window.prompt(), which the app WebViews can't show.
export default class extends Controller {
  static targets = [ "status" ]
  static values = { url: String, text: String, linkedin: String, image: String }

  get native() { return window.BrethreignNative }
  get inApp() { return /Hotwire Native|Turbo Native/.test(navigator.userAgent) }

  copyLink() { this.copy(this.urlValue, "Link copied") }
  copyMessage() { this.copy(this.textValue, "Message copied. Paste it anywhere.") }
  copyLinkedin() { this.copy(this.linkedinValue, "LinkedIn message copied") }

  async share() {
    try {
      if (typeof this.native?.share === "function") {
        this.native.share(this.textValue, "Start your community on Brethreign")
        return
      }
      if (navigator.share) {
        await navigator.share({ title: "Start your community on Brethreign", text: this.textValue })
        return
      }
    } catch (error) {
      if (error?.name === "AbortError") return
    }
    this.copy(this.textValue, "Message copied. Paste it anywhere.")
  }

  async shareImage() {
    const url = new URL(this.imageValue, window.location.origin).href
    if (!this.inApp) {
      try {
        const blob = await (await fetch(url)).blob()
        const file = new File([ blob ], "Brethreign-Bring-Your-Community.jpg", { type: blob.type || "image/jpeg" })
        if (navigator.canShare?.({ files: [ file ] })) {
          await navigator.share({ files: [ file ], text: this.textValue })
          return
        }
      } catch (error) {
        if (error?.name === "AbortError") return
      }
      const a = document.createElement("a")
      a.href = url
      a.download = "Brethreign-Bring-Your-Community.jpg"
      a.rel = "noopener"
      document.body.appendChild(a)
      a.click()
      a.remove()
      this.say("Downloading the one-pager")
      return
    }
    // In the apps: open the image on its own page; press and hold it to save or share.
    window.location.href = url
  }

  async copy(text, done) {
    const ok = await copyText(text)
    this.say(ok ? done : "Couldn't copy here. Press and hold the text to copy it.")
  }

  say(message) {
    if (!this.hasStatusTarget) return
    this.statusTarget.textContent = message
    clearTimeout(this.timer)
    this.timer = setTimeout(() => { this.statusTarget.textContent = "" }, 3000)
  }
}
