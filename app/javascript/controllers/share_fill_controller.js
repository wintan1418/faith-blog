import { Controller } from "@hotwired/stimulus"
import { available, pending, files, clear } from "../share_inbox"

// A breath or status started from /share: put the shared photos into the
// form's own file input, as if the member had picked them, so the usual
// previews, checks and upload all apply. The words come in as ?prefill.
// Once the form is sent, the phone app lets go of the share, and /share
// (where the app returns) says it's done instead of offering it again.
export const DONE_KEY = "share-inbox-done"

export default class extends Controller {
  static values = { input: String, max: { type: Number, default: 1 } }

  async connect() {
    if (!available()) return
    const share = await pending()
    if (!share) return
    this.form = this.element.querySelector("form")
    this.onSubmit = () => {
      try { sessionStorage.setItem(DONE_KEY, "1") } catch { /* private mode */ }
      clear()
    }
    this.form?.addEventListener("submit", this.onSubmit)
    const photos = share.files.filter(f => (f.type || "").startsWith("image/"))
    if (!photos.length) return
    const input = this.element.querySelector(this.inputValue)
    if (!input) return
    const picked = await files({ files: photos }, this.maxValue)
    if (!picked.length) return
    const transfer = new DataTransfer()
    picked.forEach(f => transfer.items.add(f))
    input.files = transfer.files
    input.dispatchEvent(new Event("change", { bubbles: true }))
  }

  disconnect() {
    this.form?.removeEventListener("submit", this.onSubmit)
  }
}
