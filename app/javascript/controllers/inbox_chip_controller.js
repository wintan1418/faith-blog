import { Controller } from "@hotwired/stimulus"

// The Messages chip, bottom right on computers (shared/_inbox_chip). It shows
// the last three people you talked with and your unread count; tap it and
// your recent chats slide up in a drawer (a turbo-frame from /inbox/drawer),
// where a chat opens without leaving the page.
//
// - Only on screens wide enough for it (DESKTOP); the CSS hides it elsewhere,
//   and nothing loads there.
// - The unread count comes from live_badges_controller ("badges:applied"); a
//   change refreshes the faces and, if it's showing, the list.
// - Open or closed is remembered, so it stays as you left it across pages and
//   visits. The element is data-turbo-permanent, so an open chat stays open.
const DESKTOP = "(min-width: 1025px) and (hover: hover)"
const KEY = "brethreign:inbox-chip-open"

export default class extends Controller {
  static targets = ["chip", "facesBox", "count", "drawer", "frame", "faces"]
  static values = { src: String, count: Number }

  connect() {
    this.onBadges = (event) => this.badges(event.detail || {})
    window.addEventListener("badges:applied", this.onBadges)
    this.showCount()
    if (!window.matchMedia(DESKTOP).matches) return

    this.load()
    let open = false
    try { open = localStorage.getItem(KEY) === "1" } catch (_) {}
    if (open) this.open()
  }

  disconnect() {
    window.removeEventListener("badges:applied", this.onBadges)
  }

  // The list (and so the faces) loads once per page load, in the background.
  load() {
    if (this.frameTarget.getAttribute("src")) return
    this.frameTarget.src = this.srcValue
  }

  // The list's template carries the faces for the chip.
  facesTargetConnected(template) {
    this.facesBoxTarget.replaceChildren(template.content.cloneNode(true))
  }

  toggle() {
    this.drawerTarget.hidden ? this.open() : this.close()
  }

  open() {
    this.load()
    this.drawerTarget.hidden = false
    this.element.classList.add("is-open")
    this.chipTarget.setAttribute("aria-expanded", "true")
    this.remember(true)
  }

  close() {
    this.drawerTarget.hidden = true
    this.element.classList.remove("is-open")
    this.chipTarget.setAttribute("aria-expanded", "false")
    this.remember(false)
    // Back to the chip for keyboard users, without a ring after a click.
    this.chipTarget.focus({ preventScroll: true, focusVisible: false })
  }

  remember(open) {
    try { localStorage.setItem(KEY, open ? "1" : "0") } catch (_) { /* private mode: just this page */ }
  }

  badges({ messages }) {
    if (messages == null || messages === this.countValue) return
    this.countValue = messages
    this.showCount()
    // New or read messages: fresh faces, and a fresh list unless a chat is
    // open in the drawer (that chat updates itself).
    // (Opening a chat reads it, which changes the count: the frame is already
    // on its way to that chat, so its src says so before the chat arrives.)
    const src = this.frameTarget.getAttribute("src") || ""
    if (src && !src.includes("drawer=1")) this.frameTarget.reload()
  }

  showCount() {
    const n = this.countValue
    this.countTarget.hidden = n <= 0
    this.countTarget.textContent = n > 99 ? "99+" : String(n)
    this.chipTarget.setAttribute("aria-label", n > 0 ? `Messages, ${n} unread` : "Messages")
  }
}
