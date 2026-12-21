import { Controller } from "@hotwired/stimulus"

// A feed photo comes in softly: blurred and faint until it has loaded, then
// clear. Images already in the cache show at once (no flash).
export default class extends Controller {
  connect() {
    const img = this.element
    if (img.complete && img.naturalWidth > 0) return
    img.classList.add("is-loading")
    this.done = () => img.classList.remove("is-loading")
    img.addEventListener("load", this.done, { once: true })
    img.addEventListener("error", this.done, { once: true })
  }

  disconnect() {
    if (!this.done) return
    this.element.removeEventListener("load", this.done)
    this.element.removeEventListener("error", this.done)
  }
}
