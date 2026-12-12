import { Controller } from "@hotwired/stimulus"

// The "Celebrate" form: picking an occasion swaps which boxes are asked for
// (and what they're called), and the card preview fills in as you type.
// Without JavaScript every box simply shows and the server sorts it out.
export default class extends Controller {
  static targets = ["kind", "field", "label", "input", "emoji", "cardTitle", "sentence", "thanks", "thanksLine"]
  static values = { kinds: Object }

  connect() { this.refresh() }

  current() {
    const picked = this.kindTargets.find((radio) => radio.checked) || this.kindTargets[0]
    return this.kindsValue[picked.value]
  }

  refresh() {
    const kind = this.current()
    if (!kind) return
    this.fieldTargets.forEach((wrap) => {
      const spec = kind.fields[wrap.dataset.name]
      const input = wrap.querySelector("input")
      wrap.hidden = !spec
      input.disabled = !spec
      if (!spec) return
      wrap.querySelector("[data-milestone-form-target='label']").textContent = spec.label
      input.placeholder = spec.hint || ""
      input.required = !!spec.required
    })
    this.preview()
  }

  preview() {
    const kind = this.current()
    if (!kind) return
    const value = (name) => {
      const input = this.inputTargets.find((el) => el.name === name && !el.disabled)
      return input ? input.value.trim() : ""
    }
    const hint = (name) => (kind.fields[name] ? (kind.fields[name].hint || "…") : "")
    const org = value("org")
    const years = parseInt(value("years"), 10)
    const yearsLabel = years > 0 ? `${years} ${years === 1 ? "year" : "years"}` : "… years"
    const sentence = (org ? kind.sentence_with_org : kind.sentence)
      .replace("%{title}", value("title") || hint("title"))
      .replace("%{org}", org)
      .replace("%{years}", yearsLabel)
    this.emojiTarget.textContent = kind.emoji
    this.cardTitleTarget.textContent = kind.card
    this.sentenceTarget.textContent = `${sentence}!`
    if (this.hasThanksTarget) this.thanksLineTarget.hidden = !this.thanksTarget.checked
  }
}
