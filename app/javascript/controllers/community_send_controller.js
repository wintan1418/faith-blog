import { Controller } from "@hotwired/stimulus"

// Sending feels instant, on any network. The moment you press Send (the
// message box or a thread's reply box), your words appear where they will
// land, faded, marked "Sending…", and the box empties for the next thought.
// When the server confirms, the real message takes their place. If it can't
// go (no connection, or the server says why), the faded copy goes, your words
// come back into the box and the reason shows under it.
//
// targets: input (the textarea), error (where a reason is shown)
// values:  place: "list" (append to the channel) or "thread" (above this form)
export default class extends Controller {
  static targets = ["input", "error"]
  static values = { place: String }

  start(event) {
    if (event.target !== this.element) return
    const text = this.inputTarget.value.trim()
    const pictures = this.element.querySelectorAll("input[type=file]")
    const attached = Array.from(pictures).reduce((sum, input) => sum + input.files.length, 0)
    if (!text && !attached) return

    this.words = this.inputTarget.value
    if (this.hasErrorTarget) this.errorTarget.textContent = ""
    this.pending = this.draw(text || (attached === 1 ? "Sending a file…" : `Sending ${attached} files…`))
    this.inputTarget.value = ""
    this.inputTarget.dispatchEvent(new Event("input", { bubbles: true })) // resize, clear the saved draft
  }

  finish(event) {
    if (event.target !== this.element || !this.pending) return
    const pending = this.pending
    this.pending = null
    const { success, fetchResponse } = event.detail || {}

    if (success && !fetchResponse?.redirected) {
      pending.querySelector(".csl-pending-state").textContent = "Sent"
      setTimeout(() => pending.remove(), 350) // the real one has arrived by now
      return
    }

    pending.remove()
    if (!this.inputTarget.value) {
      this.inputTarget.value = this.words || ""
      this.inputTarget.dispatchEvent(new Event("input", { bubbles: true }))
    }
    // The server's reason arrives as a stream into the error spot; without a
    // response at all, it was the connection.
    if (!fetchResponse && this.hasErrorTarget) this.errorTarget.textContent = "Couldn't send. Check your connection and try again."
  }

  draw(text) {
    const kind = this.placeValue === "thread" ? "community-pending-reply" : "community-pending"
    const template = document.getElementById(kind)
    if (!template) return document.createElement("i")
    const node = template.content.firstElementChild.cloneNode(true)
    node.className = node.dataset.pendingClass
    node.querySelector(".csl-pending-text").textContent = text
    if (this.placeValue === "thread") {
      this.element.before(node)
    } else {
      document.getElementById("cw-posts")?.append(node)
      window.dispatchEvent(new CustomEvent("community:sent"))
    }
    return node
  }
}
