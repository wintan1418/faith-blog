import { Controller } from "@hotwired/stimulus"

// "Send to people" for a reel: filter connections by name and keep the Send
// button's count in step with who is ticked (up to the server's limit of 10).
export default class extends Controller {
  static targets = ["person", "submit"]
  static values = { max: { type: Number, default: 10 } }

  filter(event) {
    const query = event.target.value.trim().toLowerCase()
    this.personTargets.forEach((row) => { row.hidden = query && !row.dataset.name.includes(query) })
  }

  count() {
    const ticked = this.element.querySelectorAll("input[name='user_ids[]']:checked")
    const full = ticked.length >= this.maxValue
    this.element.querySelectorAll("input[name='user_ids[]']:not(:checked)").forEach((box) => { box.disabled = full })
    this.submitTarget.disabled = ticked.length === 0
    this.submitTarget.textContent = ticked.length ? `Send to ${ticked.length}` : "Send"
  }
}
