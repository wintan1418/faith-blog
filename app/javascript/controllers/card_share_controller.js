import { Controller } from "@hotwired/stimulus"

// The business card's Share and Copy buttons: the phone's share sheet in the
// app or browser where there is one, otherwise the link is copied.
export default class extends Controller {
  static values = { url: String, title: String }

  async share(event) {
    event.preventDefault()
    const text = `${this.titleValue}\n${this.urlValue}`
    const native = window.BrethreignNative
    if (native?.share) return native.share(text, this.titleValue)
    if (navigator.share) {
      try { return await navigator.share({ title: this.titleValue, url: this.urlValue }) } catch (error) { if (error?.name === "AbortError") return }
    }
    this.copy(event)
  }

  // "Save contact". A browser downloads the .vcf from the link. The apps
  // can't open a download from the web view, so the phone takes the file:
  // straight into Contacts on builds with saveContact, the share sheet
  // ("Contacts", "Save to Files", any app) on builds with shareFile.
  saveContact(event) {
    const native = window.BrethreignNative
    const url = event.currentTarget.href
    const name = new URL(url).pathname.split("/").pop()
    try {
      if (typeof native?.saveContact === "function") { event.preventDefault(); return native.saveContact(url) }
      if (typeof native?.shareFile === "function") { event.preventDefault(); return native.shareFile(url, name, "text/x-vcard", "") }
    } catch (_) { /* the link still downloads it */ }
  }

  // "Card picture for your status or story". A browser opens the PNG in a
  // new tab. The apps must never follow the link: Hotwire Native turns it
  // into a page visit, the answer is an image and not a page, and the
  // screen fails to load. In the apps the picture goes to the share sheet.
  async shareImage(event) {
    if (!this.inApp) return

    event.preventDefault()
    const url = new URL(event.currentTarget.href, window.location.origin).href
    const name = new URL(url).pathname.split("/").filter(Boolean).slice(-2, -1)[0] + "-brethren-card.png"
    const text = `${this.titleValue}\n${this.urlValue}`
    const native = window.BrethreignNative

    if (typeof native?.shareFile === "function") {
      try { return native.shareFile(url, name, "image/png", text) } catch (_) { /* try the next way */ }
    }
    try {
      const blob = await (await fetch(url, { credentials: "same-origin" })).blob()
      if (typeof native?.shareImage === "function") return native.shareImage(await this.dataUrl(blob), text)
      const file = new File([ blob ], name, { type: blob.type || "image/png" })
      if (navigator.canShare?.({ files: [ file ] })) return await navigator.share({ files: [ file ], text })
    } catch (error) {
      if (error?.name === "AbortError") return
    }
    this.toast("Couldn't share the picture here. Open your card on brethreign.com to save it.")
  }

  get inApp() { return /Hotwire Native|Turbo Native/.test(navigator.userAgent) }

  dataUrl(blob) {
    return new Promise((resolve, reject) => {
      const reader = new FileReader()
      reader.onload = () => resolve(reader.result)
      reader.onerror = () => reject(reader.error)
      reader.readAsDataURL(blob)
    })
  }

  async copy(event) {
    event?.preventDefault()
    try {
      if (window.BrethreignNative?.copy) window.BrethreignNative.copy(this.urlValue)
      else await navigator.clipboard.writeText(this.urlValue)
      this.toast("Link copied")
    } catch {
      this.toast(this.urlValue)
    }
  }

  toast(message) {
    const holder = document.getElementById("flash_messages")
    if (!holder) return
    holder.innerHTML = `<div class="fc-toast-stack" data-controller="flash">
      <div class="fc-toast is-success" role="status" data-flash-target="message">
        <span class="fc-toast-dot" aria-hidden="true"></span><span class="fc-toast-text"></span>
        <button type="button" class="fc-toast-close" data-action="click->flash#dismiss" aria-label="Dismiss">×</button>
      </div></div>`
    holder.querySelector(".fc-toast-text").textContent = message
  }
}
