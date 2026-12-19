import { Controller } from "@hotwired/stimulus"

// A quiet community channel offers a few openers. Tapping one puts it in the
// message box, cursor at the end, ready to finish and send.
export default class extends Controller {
  use({ params: { text } }) {
    const box = document.querySelector(".csl-dock .cw-editor-text")
    if (!box) return
    box.value = text
    box.dispatchEvent(new Event("input", { bubbles: true }))
    box.focus()
    box.setSelectionRange(text.length, text.length)
  }
}
