import { Controller } from "@hotwired/stimulus"

// Footer "Cookie settings": asks the consent banner (ad_consent_controller) to open again.
export default class extends Controller {
  open() {
    window.dispatchEvent(new Event("fc:cookie-settings"))
  }
}
