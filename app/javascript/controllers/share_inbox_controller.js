import { Controller } from "@hotwired/stimulus"
import { pending, files, clear } from "../share_inbox"
import { DONE_KEY } from "./share_fill_controller"

// /share: what was shared from another app, and where it can go. Photos and
// text go to a new breath (up to five photos) or to your status (one photo,
// or the text on a coloured card).
export default class extends Controller {
  static targets = ["loading", "empty", "done", "dropped", "ready", "photos", "text", "breath", "status", "note"]
  static values = { breathUrl: String, statusUrl: String, maxPhotos: Number, captionMax: Number, textMax: Number }

  async connect() {
    const share = await pending()
    this.loadingTarget.hidden = true
    if (!share) {
      // Back here after posting it (the app returns to this page): say so.
      let done = false
      try { done = sessionStorage.getItem(DONE_KEY) === "1"; sessionStorage.removeItem(DONE_KEY) } catch { /* private mode */ }
      ;(done ? this.doneTarget : this.emptyTarget).hidden = false
      return
    }

    const photos = share.files.filter(f => (f.type || "").startsWith("image/"))
    const text = share.text.trim()
    this.showText(text)
    await this.showPhotos(share, photos.length)

    this.breathTarget.href = this.link(this.breathUrlValue, { from_share: 1, prefill: text })
    if (photos.length) {
      this.statusTarget.href = this.link(this.statusUrlValue, { kind: "photo", from_share: 1, prefill: text.slice(0, this.captionMaxValue) })
    } else {
      this.statusTarget.href = this.link(this.statusUrlValue, { prefill: text.slice(0, this.textMaxValue) })
    }
    const notes = []
    if (photos.length > this.maxPhotosValue) notes.push(`A breath takes up to ${this.maxPhotosValue} photos, so the first ${this.maxPhotosValue} are used.`)
    if (photos.length > 1) notes.push("A status shows one photo: the first one.")
    this.noteTarget.textContent = notes.join(" ")
    this.noteTarget.hidden = notes.length === 0
    this.readyTarget.hidden = false
  }

  disconnect() {
    (this.urls || []).forEach(url => URL.revokeObjectURL(url))
  }

  showText(text) {
    this.textTarget.textContent = text
    this.textTarget.hidden = !text
  }

  async showPhotos(share, count) {
    if (!count) { this.photosTarget.hidden = true; return }
    const list = await files({ files: share.files.filter(f => (f.type || "").startsWith("image/")) }, this.maxPhotosValue)
    this.urls = list.map(f => URL.createObjectURL(f))
    this.urls.forEach(url => {
      const img = document.createElement("img")
      img.src = url
      img.alt = ""
      img.className = "shx-photo"
      this.photosTarget.append(img)
    })
    this.photosTarget.hidden = false
  }

  link(base, params) {
    const url = new URL(base, window.location.origin)
    Object.entries(params).forEach(([key, value]) => { if (value !== "" && value != null) url.searchParams.set(key, value) })
    return url.pathname + url.search
  }

  // Let go of it here and say so; the app's back button or the feed link
  // takes them on (a visit from here can't replace the app's tab).
  async discard(event) {
    event.preventDefault()
    await clear()
    this.readyTarget.hidden = true
    this.droppedTarget.hidden = false
  }
}
