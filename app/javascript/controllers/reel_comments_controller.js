import { Controller } from "@hotwired/stimulus"

// The comments sheet on a reel: like a comment, reply to one (the reply joins
// that comment's thread), and tap an emoji to add it to what you're writing.
export default class extends Controller {
  static targets = [ "input", "parent", "replying", "replyName" ]
  static values = { signedIn: Boolean }

  reply(event) {
    const { parentId, name } = event.currentTarget.dataset
    this.parentTarget.value = parentId
    this.replyNameTarget.textContent = name
    this.replyingTarget.hidden = false
    if (!this.inputTarget.value.startsWith(`@${name}`)) this.inputTarget.value = `@${name} ${this.inputTarget.value}`
    this.inputTarget.focus()
  }

  cancelReply() {
    this.parentTarget.value = ""
    this.replyingTarget.hidden = true
    this.inputTarget.value = this.inputTarget.value.replace(/^@\S+\s/, "")
  }

  emoji(event) {
    const input = this.inputTarget
    const at = input.selectionStart ?? input.value.length
    input.value = input.value.slice(0, at) + event.currentTarget.dataset.emoji + input.value.slice(input.selectionEnd ?? at)
    input.focus()
  }

  async like(event) {
    const button = event.currentTarget
    if (!this.signedInValue) return
    button.disabled = true
    try {
      const res = await fetch(button.dataset.url, {
        method: "POST", credentials: "same-origin",
        headers: { Accept: "application/json", "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content }
      })
      if (!res.ok) return
      const data = await res.json()
      button.classList.toggle("is-on", data.liked)
      button.setAttribute("aria-pressed", String(data.liked))
      button.querySelector("[data-count]").textContent = data.likes > 0 ? data.likes : ""
    } finally {
      button.disabled = false
    }
  }
}
