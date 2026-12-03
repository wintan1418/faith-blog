import { Controller } from "@hotwired/stimulus"
import { rememberDismissal } from "../remember_dismissal"

// A card or banner with a close button, remembered on the account (every device).
export default class extends Controller {
  static values = { key: String }

  close() {
    rememberDismissal(this.keyValue)
    this.element.remove()
  }
}
