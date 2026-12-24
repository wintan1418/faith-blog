import { Controller } from "@hotwired/stimulus"

// The composer's flair chips are radio buttons, so only one can be on.
// Tapping the one that is already on turns it off again (no flair), which
// plain radios can't do. The hidden "" field sends "no flair" then.
export default class extends Controller {
  // On the chip's label (pointerdown comes before the click that checks it).
  remember(event) {
    const input = event.currentTarget.querySelector("input")
    this.wasChecked = !!input?.checked
  }

  // On the radio itself.

  toggle(event) {
    const input = event.currentTarget
    if (this.wasChecked) {
      input.checked = false
      input.dispatchEvent(new Event("change", { bubbles: true }))
    }
    this.wasChecked = false
  }
}
