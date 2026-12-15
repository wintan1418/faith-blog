import { Controller } from "@hotwired/stimulus"

// Opens a community thread when the page was reached by a link to its post
// (an alert about a reply or a mention), and brings it into view.
export default class extends Controller {
  static values = { anchor: String }

  connect() {
    if (window.location.hash !== "#" + this.anchorValue) return
    this.element.open = true
    this.element.closest("article")?.scrollIntoView({ block: "center" })
  }
}
