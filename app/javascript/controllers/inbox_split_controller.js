import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// The inbox on a computer: chats on the left, the open chat on the right.
//
// Moving between chats should feel like one screen, not a new page each time:
//   - the list keeps its scroll position when you open another chat,
//   - the row you picked lights up at once, before the chat has loaded,
//   - Up and Down (or Alt+Up / Alt+Down while writing) open the chat above
//     or below,
//   - what you were writing in a chat is still there when you come back.
//
// Phones and the apps show one screen at a time, so only the draft keeping
// applies there.
const SCROLL_KEY = "brethreign:inbox:scroll"
const DRAFT_PREFIX = "brethreign:dm-draft:"
const WIDE = "(min-width: 900px)"

export default class extends Controller {
  static targets = [ "rows" ]

  connect() {
    this.restoreScroll()
    this.restoreDraft()

    this.onKeydown = (event) => this.keydown(event)
    this.onBeforeVisit = () => this.saveScroll()
    this.onInput = (event) => { if (event.target === this.input()) this.saveDraft() }
    this.onSubmitEnd = (event) => {
      if (event.target.id === "new_message" && event.detail?.success) this.clearDraft()
    }
    document.addEventListener("keydown", this.onKeydown)
    document.addEventListener("turbo:before-visit", this.onBeforeVisit)
    this.element.addEventListener("input", this.onInput)
    this.element.addEventListener("turbo:submit-end", this.onSubmitEnd)
  }

  disconnect() {
    this.saveScroll()
    document.removeEventListener("keydown", this.onKeydown)
    document.removeEventListener("turbo:before-visit", this.onBeforeVisit)
    this.element.removeEventListener("input", this.onInput)
    this.element.removeEventListener("turbo:submit-end", this.onSubmitEnd)
  }

  // A click on a row: light it up now, so the switch feels instant.
  pick(event) {
    const row = event.target.closest?.(".msg-row")
    if (!row || event.defaultPrevented || event.button > 0 || event.metaKey || event.ctrlKey || event.shiftKey) return
    this.markActive(row)
  }

  // ── Keyboard ────────────────────────────────────────────────────────
  keydown(event) {
    if (!this.split() || event.defaultPrevented || event.isComposing) return
    if (event.key !== "ArrowUp" && event.key !== "ArrowDown") return
    if (event.metaKey || event.ctrlKey || event.shiftKey) return
    // Plain arrows move the caret while writing; Alt+arrow switches chats from anywhere.
    if (!event.altKey && this.typing(event.target)) return
    if (document.querySelector("dialog[open], [aria-modal='true']:not([hidden])")) return

    const rows = this.rows()
    if (rows.length === 0) return
    const current = rows.findIndex((row) => row.classList.contains("is-active"))
    const step = event.key === "ArrowDown" ? 1 : -1
    const next = current === -1 ? (step === 1 ? 0 : rows.length - 1) : current + step
    if (next < 0 || next >= rows.length) return

    event.preventDefault()
    const row = rows[next]
    this.markActive(row)
    row.scrollIntoView({ block: "nearest" })
    row.focus({ preventScroll: true })
    this.saveScroll()
    Turbo.visit(row.href)
  }

  // ── Helpers ─────────────────────────────────────────────────────────
  split() {
    return window.matchMedia(WIDE).matches && !document.body.classList.contains("hotwire-native")
  }

  typing(el) {
    if (!el || el === document.body) return false
    return el.isContentEditable || /^(INPUT|TEXTAREA|SELECT)$/.test(el.tagName)
  }

  rows() {
    return this.hasRowsTarget ? [ ...this.rowsTarget.querySelectorAll("a.msg-row") ] : []
  }

  markActive(row) {
    this.rows().forEach((other) => {
      const on = other === row
      other.classList.toggle("is-active", on)
      if (on) other.setAttribute("aria-current", "page")
      else other.removeAttribute("aria-current")
    })
  }

  saveScroll() {
    if (!this.hasRowsTarget || !this.split()) return
    try { sessionStorage.setItem(SCROLL_KEY, String(this.rowsTarget.scrollTop)) } catch (_) { /* private mode */ }
  }

  restoreScroll() {
    if (!this.hasRowsTarget || !this.split()) return
    let top = null
    try { top = sessionStorage.getItem(SCROLL_KEY) } catch (_) { /* private mode */ }
    if (top !== null) this.rowsTarget.scrollTop = Number(top) || 0
    // The open chat stays in view, even on the first visit.
    this.rowsTarget.querySelector("a.msg-row.is-active")?.scrollIntoView({ block: "nearest" })
  }

  input() {
    return this.element.querySelector("#new_message textarea[name='message[body]']")
  }

  draftKey() {
    const form = this.element.querySelector("#new_message")
    return form ? DRAFT_PREFIX + form.getAttribute("action") : null
  }

  saveDraft() {
    const key = this.draftKey()
    const input = this.input()
    if (!key || !input) return
    try {
      if (input.value.trim() === "") localStorage.removeItem(key)
      else localStorage.setItem(key, JSON.stringify({ body: input.value, at: Date.now() }))
    } catch (_) { /* storage full or blocked */ }
  }

  restoreDraft() {
    const key = this.draftKey()
    const input = this.input()
    if (!key || !input || input.value.trim() !== "") return
    try {
      const saved = JSON.parse(localStorage.getItem(key) || "null")
      if (!saved || Date.now() - saved.at > 7 * 24 * 60 * 60 * 1000) return localStorage.removeItem(key)
      input.value = saved.body
      // Let the composer grow and show Send. Not an input event: that would
      // tell the other person "typing…" when nobody is.
      requestAnimationFrame(() => {
        const form = input.form
        form && this.application.getControllerForElementAndIdentifier(form, "dm-composer")?.onInput()
      })
    } catch (_) { /* unreadable: ignore */ }
  }

  clearDraft() {
    const key = this.draftKey()
    try { if (key) localStorage.removeItem(key) } catch (_) { /* ignore */ }
  }
}
