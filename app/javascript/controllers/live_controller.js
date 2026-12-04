import { Controller } from "@hotwired/stimulus"

// Live Moments: share the page (native share sheet, else copy the link),
// count the characters left in an update, and, for guests who can't hold a
// live connection, refresh the wall every few seconds while the tab is open.
export default class extends Controller {
  static targets = ["input", "left", "toast"]
  static values = { url: String, title: String, max: Number, poll: Number, src: String }

  connect() {
    if (this.pollValue > 0 && this.srcValue) {
      this.timer = setInterval(() => this.refresh(), this.pollValue * 1000)
    }
  }

  disconnect() {
    clearInterval(this.timer)
    clearTimeout(this.toastTimer)
  }

  refresh() {
    if (document.hidden) return
    const frame = this.element.querySelector("turbo-frame#live_wall")
    if (!frame) return
    if (frame.getAttribute("src") === this.srcValue) frame.reload()
    else frame.src = this.srcValue
  }

  count() {
    if (!this.hasInputTarget || !this.hasLeftTarget) return
    const left = this.maxValue - this.inputTarget.value.length
    this.leftTarget.textContent = left
    this.leftTarget.classList.toggle("is-low", left < 30)
  }

  async share() {
    const url = this.urlValue || window.location.href
    const native = window.BrethreignNative
    try {
      if (native?.share) return native.share(url, this.titleValue)
      if (navigator.share) return await navigator.share({ title: this.titleValue, text: this.titleValue, url })
    } catch (e) {
      if (e?.name === "AbortError") return
    }
    try {
      await navigator.clipboard.writeText(url)
      this.showToast()
    } catch (e) {
      window.prompt("Copy this link", url)
    }
  }

  showToast() {
    if (!this.hasToastTarget) return
    this.toastTarget.hidden = false
    clearTimeout(this.toastTimer)
    this.toastTimer = setTimeout(() => { this.toastTarget.hidden = true }, 3500)
  }
}
