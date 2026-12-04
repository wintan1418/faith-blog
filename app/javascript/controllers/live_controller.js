import { Controller } from "@hotwired/stimulus"

// Live Moments: share the page (native share sheet, else copy the link),
// count the characters left in an update, and, for guests who can't hold a
// live connection, refresh the wall every few seconds while the tab is open.
export default class extends Controller {
  static targets = ["input", "left", "toast", "h", "m", "s", "clock"]
  static values = { url: String, title: String, max: Number, poll: Number, src: String, startsAt: String, compact: Boolean, cheerUrl: String, local: Boolean }

  connect() {
    if (this.startsAtValue) {
      this.tick()
      this.clock = setInterval(() => this.tick(), 1000)
    }
    if (this.pollValue > 0 && this.srcValue) {
      this.timer = setInterval(() => this.refresh(), this.pollValue * 1000)
    }
  }

  disconnect() {
    clearInterval(this.timer)
    clearInterval(this.clock)
    clearTimeout(this.toastTimer)
  }

  // Countdown to the start; at zero the page reloads into its LIVE state.
  tick() {
    const ms = new Date(this.startsAtValue) - Date.now()
    if (ms <= 0) {
      clearInterval(this.clock)
      if (this.compactValue) { if (this.hasClockTarget) this.clockTarget.textContent = "Starting" }
      else setTimeout(() => window.location.reload(), 1500)
      return
    }
    const t = Math.floor(ms / 1000)
    const h = Math.floor(t / 3600), m = Math.floor((t % 3600) / 60), s = t % 60
    const pad = n => String(n).padStart(2, "0")
    if (this.hasHTarget) this.hTarget.textContent = pad(h)
    if (this.hasMTarget) this.mTarget.textContent = pad(m)
    if (this.hasSTarget) this.sTarget.textContent = pad(s)
    if (this.hasClockTarget) this.clockTarget.textContent = h > 0 ? `In ${h}h ${pad(m)}m` : `In ${m}:${pad(s)}`
  }

  // Cheer: members see it come back from the server like everyone else;
  // guests (no live connection) see their own straight away.
  cheer(event) {
    const button = event.currentTarget
    const emoji = button.dataset.emoji
    button.classList.remove("is-pop"); void button.offsetWidth; button.classList.add("is-pop")
    if (this.localValue) this.float(emoji)
    const token = document.querySelector('meta[name="csrf-token"]')?.content || ""
    const body = new FormData()
    body.set("emoji", emoji)
    fetch(this.cheerUrlValue, { method: "POST", body, headers: { "X-CSRF-Token": token }, credentials: "same-origin" }).catch(() => {})
  }

  float(emoji) {
    const burst = document.getElementById("live_burst")
    if (!burst) return
    const el = document.createElement("span")
    el.className = "lv-float"
    el.textContent = emoji
    el.setAttribute("data-controller", "live-float")
    burst.appendChild(el)
  }

  refresh() {
    if (document.hidden) return
    const frame = this.element.querySelector("turbo-frame#live_wall")
    if (!frame) return
    if (frame.getAttribute("src") === this.srcValue) frame.reload()
    else frame.src = this.srcValue
  }

  // Tap an emoji to drop it in where the cursor is.
  addEmoji(event) {
    if (!this.hasInputTarget) return
    const input = this.inputTarget
    const emoji = event.currentTarget.dataset.emoji
    const max = this.maxValue || input.maxLength
    if (max > 0 && input.value.length + emoji.length > max) return
    const start = input.selectionStart ?? input.value.length
    const end = input.selectionEnd ?? input.value.length
    input.value = input.value.slice(0, start) + emoji + input.value.slice(end)
    const caret = start + emoji.length
    input.focus({ preventScroll: true })
    input.setSelectionRange(caret, caret)
    this.count()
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
