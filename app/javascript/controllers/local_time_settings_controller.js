import { Controller } from "@hotwired/stimulus"

// Privacy settings: the time zone picker shows only when "Set my time zone
// automatically" is off.
export default class extends Controller {
  static targets = ["auto", "pick"]

  toggle() {
    this.pickTarget.hidden = this.autoTarget.checked
  }
}
