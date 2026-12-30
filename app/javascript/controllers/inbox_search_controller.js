import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// The inbox search box: the list narrows as the member types.
//
// A short pause after the last key (DEBOUNCE_MS), then the server sends the
// matching rows (conversations#filter, a turbo stream that updates #msg_rows).
// Only the rows change, so the box keeps its focus and caret, and nothing
// reloads in the apps. A newer search cancels the one still on its way, and
// an answer that comes back late is dropped, so the list always matches the
// box.
//
// The address keeps ?q= (replaced, never a new history entry per key), so
// Back and refresh come back to the same search.
const DEBOUNCE_MS = 200

export default class extends Controller {
  static targets = [ "input", "clear" ]
  static values = { url: String, open: String }

  connect() {
    // Back shows Turbo's saved copy of the page: the box, list and address
    // should all say the same thing.
    const q = this.addressQuery()
    if (this.inputTarget.value.trim() !== q) this.inputTarget.value = q
    this.sent = q
    this.showState()

    // A new message moves its chat to the top live, even one the search
    // leaves out: ask again once it is in.
    this.onStream = (event) => {
      const stream = event.target
      if (!this.sent || stream.getAttribute("target") !== "msg_rows" || stream.getAttribute("action") !== "prepend") return
      requestAnimationFrame(() => this.search({ force: true }))
    }
    document.addEventListener("turbo:before-stream-render", this.onStream)
  }

  disconnect() {
    clearTimeout(this.timer)
    this.request?.abort()
    document.removeEventListener("turbo:before-stream-render", this.onStream)
  }

  type() {
    this.showState()
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.search(), DEBOUNCE_MS)
  }

  // Enter (or the keyboard's Search key) searches now instead of leaving the page.
  submit(event) {
    event.preventDefault()
    clearTimeout(this.timer)
    this.search()
    // On a phone, put the keyboard away so the results can be seen.
    if (window.matchMedia("(pointer: coarse)").matches) this.inputTarget.blur()
  }

  key(event) {
    if (event.key !== "Escape" || this.inputTarget.value === "") return
    event.preventDefault()
    this.clear()
  }

  clear() {
    this.inputTarget.value = ""
    this.inputTarget.focus()
    this.showState()
    clearTimeout(this.timer)
    this.search()
  }

  async search({ force = false } = {}) {
    const q = this.inputTarget.value.trim()
    if (!force && q === this.sent) return
    this.sent = q

    this.request?.abort()
    const request = this.request = new AbortController()
    try {
      const response = await fetch(this.filterUrl(q), {
        headers: { Accept: "text/vnd.turbo-stream.html" },
        credentials: "same-origin",
        signal: request.signal
      })
      const body = await response.text()
      if (request !== this.request) return // a newer search is on its way
      // A slow-down notice comes back as a stream too (the flash).
      if (response.headers.get("Content-Type")?.includes("turbo-stream")) Turbo.renderStreamMessage(body)
      if (response.ok) this.rememberInAddress(q)
    } catch (error) {
      if (error.name !== "AbortError") this.sent = null // offline: the next key tries again
    }
  }

  // ── Helpers ─────────────────────────────────────────────────────────
  filterUrl(q) {
    const url = new URL(this.urlValue, window.location.origin)
    const filter = new URL(window.location.href).searchParams.get("filter")
    if (filter) url.searchParams.set("filter", filter)
    if (this.openValue) url.searchParams.set("open", this.openValue)
    if (q) url.searchParams.set("q", q)
    return url
  }

  addressQuery() {
    return (new URL(window.location.href).searchParams.get("q") || "").trim()
  }

  rememberInAddress(q) {
    const url = new URL(window.location.href)
    if (q) url.searchParams.set("q", q)
    else url.searchParams.delete("q")
    if (url.href !== window.location.href) history.replaceState(history.state, "", url)
  }

  // The clear button, and the statuses and Active now rows stepping aside
  // while a search is on.
  showState() {
    const on = this.inputTarget.value.trim() !== ""
    this.clearTarget.hidden = this.inputTarget.value === ""
    this.element.classList.toggle("is-searching", on)
  }
}
