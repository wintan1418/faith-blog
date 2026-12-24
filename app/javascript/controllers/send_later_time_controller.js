import { Controller } from "@hotwired/stimulus"
import { toLocalInput } from "./send_later_controller"

// Editing a scheduled message: show its time in this device's zone, and send
// the chosen time back as ISO.
export default class extends Controller {
  static targets = ["picker", "iso"]

  connect() {
    this.pickerTarget.value = toLocalInput(new Date(this.pickerTarget.dataset.iso))
    this.pickerTarget.min = toLocalInput(new Date())
  }

  fill(event) {
    const at = new Date(this.pickerTarget.value)
    if (Number.isNaN(at.getTime())) {
      event.preventDefault()
      return
    }
    this.isoTarget.value = at.toISOString()
  }
}
