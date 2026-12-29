import { Controller } from "@hotwired/stimulus"

// Fellowship's start screen: the second face and the button follow who is
// picked ("Invite Tola", or "Find someone" for anyone online).
export default class extends Controller {
  static targets = ["label", "initial", "face"]

  pick(event) {
    const { name, initial } = event.target.dataset
    this.labelTarget.textContent = name ? `Invite ${name}` : "Find someone"
    this.initialTarget.textContent = initial || "+"
    this.faceTarget.classList.toggle("is-open", !name)
  }
}
