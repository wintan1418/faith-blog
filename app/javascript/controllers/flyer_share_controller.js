import { Controller } from "@hotwired/stimulus"
import { copyText } from "../copy_text"

// Shares a flyer together with its ready write-up (the remote AI work
// guides). One tap hands both to the phone's share sheet; where a share
// sheet can't take a file, the write-up is copied and the flyer is saved.
// Works on the web and inside the iPhone and Android apps: copying goes
// through copyText, never window.prompt(), which the app WebViews can't show.
export default class extends Controller {
  static targets = [ "status", "webOnly" ]
  static values = { title: String, text: String, url: String, image: String, imageName: String }

  get native() { return window.BrethreignNative }
  get inApp() { return /Hotwire Native|Turbo Native/.test(navigator.userAgent) }

  connect() {
    // In the apps a link to the image opens as a broken screen.
    if (this.inApp) this.webOnlyTargets.forEach(el => { el.hidden = true })
  }

  copyText() { this.copy(this.textValue, "Write-up copied. Paste it anywhere.") }
  copyLink() { this.copy(this.urlValue, "Link copied") }

  async share() {
    const imageUrl = new URL(this.imageValue, window.location.origin).href

    // Android app: the native bridge downloads the flyer and shares the file.
    if (typeof this.native?.shareFile === "function") {
      try { this.native.shareFile(imageUrl, this.imageNameValue, "image/png", this.textValue); return } catch { /* fall through */ }
    }

    // iPhone app and phone browsers: the flyer and the write-up together.
    try {
      const blob = await (await fetch(imageUrl)).blob()
      const file = new File([ blob ], this.imageNameValue, { type: blob.type || "image/png" })
      if (navigator.canShare?.({ files: [ file ] })) {
        // Some apps drop the text when a file is attached, so it is also
        // put on the clipboard, ready to paste as the caption.
        await copyText(this.textValue)
        await navigator.share({ files: [ file ], text: this.textValue, title: this.titleValue })
        return
      }
    } catch (error) {
      if (error?.name === "AbortError") return
    }

    // No file sharing here: share the write-up, or copy it.
    try {
      if (typeof this.native?.share === "function") { this.native.share(this.textValue, this.titleValue); return }
      if (navigator.share) { await navigator.share({ title: this.titleValue, text: this.textValue }); return }
    } catch (error) {
      if (error?.name === "AbortError") return
    }
    this.copy(this.textValue, "Write-up copied. Save the flyer and post them together.")
  }

  async copy(text, done) {
    const ok = await copyText(text)
    this.say(ok ? done : "Couldn't copy here. Open the write-up below and copy it.")
  }

  say(message) {
    if (!this.hasStatusTarget) return
    this.statusTarget.textContent = message
    clearTimeout(this.timer)
    this.timer = setTimeout(() => { this.statusTarget.textContent = "" }, 4000)
  }

  disconnect() { clearTimeout(this.timer) }
}
