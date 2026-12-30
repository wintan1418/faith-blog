import { Controller } from "@hotwired/stimulus"
import { copyText } from "../copy_text"

// Share a "start your community" invite: copy the tracked link or a ready
// message, open the phone's share sheet, or share the one-pager image.
// Used by Admin → Outreach and by members' "Invite a leader or
// organisation" tab.
// Works on the web and inside the iPhone/Android apps: copying goes through
// the shared copyText helper (app bridge, clipboard, hidden textarea) and
// never window.prompt(), which the app WebViews can't show.
export default class extends Controller {
  static targets = [ "status", "webOnly" ]
  static values = { url: String, text: String, linkedin: String, image: String, imageName: { type: String, default: "Brethreign-Start-Your-Community.jpg" } }

  get native() { return window.BrethreignNative }
  get inApp() { return /Hotwire Native|Turbo Native/.test(navigator.userAgent) }

  connect() {
    // In the apps a link to the .jpg opens as a broken screen, so the plain
    // download link is web-only; "Share image…" hands the file to the phone.
    if (this.inApp) this.webOnlyTargets.forEach(el => { el.hidden = true })
  }

  select(event) { event.target.select() }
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
    const name = this.imageNameValue
    // Android app: the native bridge downloads the flyer and shares the file.
    if (typeof this.native?.shareFile === "function") {
      try { this.native.shareFile(url, name, "image/jpeg", this.textValue); return } catch (_) { /* fall through */ }
    }
    // iPhone app and phone browsers: share the file through the share sheet.
    try {
      const blob = await (await fetch(url)).blob()
      const file = new File([ blob ], name, { type: blob.type || "image/jpeg" })
      if (navigator.canShare?.({ files: [ file ] })) {
        await navigator.share({ files: [ file ], text: this.textValue })
        return
      }
    } catch (error) {
      if (error?.name === "AbortError") return
    }
    if (this.inApp) {
      // Never navigate to the .jpg inside the app: share the message instead.
      this.share()
      return
    }
    const a = document.createElement("a")
    a.href = url
    a.download = name
    a.rel = "noopener"
    document.body.appendChild(a)
    a.click()
    a.remove()
    this.say("Downloading the one-pager")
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
