import { Controller } from "@hotwired/stimulus"

// /developers: the Copy button on a code sample. Where the clipboard is
// refused (some app views), the code is selected so it can be copied by hand.
export default class extends Controller {
  static targets = ["source", "button"]

  async copy() {
    const text = this.sourceTarget.textContent
    try {
      await navigator.clipboard.writeText(text)
      this.flash("Copied")
    } catch {
      const range = document.createRange()
      range.selectNodeContents(this.sourceTarget)
      const selection = window.getSelection()
      selection.removeAllRanges()
      selection.addRange(range)
      this.flash("Selected: copy it")
    }
  }

  flash(label) {
    clearTimeout(this.timer)
    this.buttonTarget.textContent = label
    this.timer = setTimeout(() => { this.buttonTarget.textContent = "Copy" }, 2000)
  }

  disconnect() { clearTimeout(this.timer) }
}
