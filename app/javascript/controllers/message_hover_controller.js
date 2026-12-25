import { Controller } from "@hotwired/stimulus"

// Computers: a message's action bar (React, Reply, Copy, ...) shows while the
// mouse is on the message, the way Messenger, WhatsApp Web and Slack do it.
//
// It used to be plain CSS :hover, so it snapped in, and vanished the instant
// the pointer slipped off the message: crossing the small gap up to the bar,
// or overshooting it by a few pixels, closed it before you could click.
// Now:
//   - It fades in (CSS, .is-hovered), and moving to another message switches
//     at once.
//   - Leaving the message starts a short grace period (HIDE_DELAY) instead of
//     closing it; coming back to the message, its bar, or the reactions pill
//     inside it keeps it open.
//   - While the quick-reaction pill or full emoji picker is open, or keyboard
//     focus is inside the message, it stays.
//
// One controller on the chat (.msg-thread), listening with delegation, so
// messages that arrive live or load while scrolling need nothing of their own.
// Touch screens are left alone: there the menu opens from a tap or a long
// press (message_menu_controller).
export const HIDE_DELAY = 400
const ITEM = ".msg-item"

export default class extends Controller {
  connect() {
    this.current = null
    this.hideTimer = null
    this.onOver = this.over.bind(this)
    this.onOut = this.out.bind(this)
    this.onFocusIn = this.focusIn.bind(this)
    this.onFocusOut = this.focusOut.bind(this)
    this.element.addEventListener("pointerover", this.onOver)
    this.element.addEventListener("pointerout", this.onOut)
    this.element.addEventListener("focusin", this.onFocusIn)
    this.element.addEventListener("focusout", this.onFocusOut)
  }

  disconnect() {
    this.element.removeEventListener("pointerover", this.onOver)
    this.element.removeEventListener("pointerout", this.onOut)
    this.element.removeEventListener("focusin", this.onFocusIn)
    this.element.removeEventListener("focusout", this.onFocusOut)
    clearTimeout(this.hideTimer)
  }

  over(event) {
    if (event.pointerType !== "mouse") return
    const item = event.target.closest?.(ITEM)
    if (!item || !this.element.contains(item)) return
    this.show(item)
  }

  out(event) {
    if (event.pointerType !== "mouse" || !this.current) return
    const to = event.relatedTarget
    // Still on the same message (its bar and pill are inside it, even where
    // they float outside its box).
    if (to && this.current.contains(to)) return
    this.scheduleHide()
  }

  focusIn(event) {
    const item = event.target.closest?.(ITEM)
    if (item && this.element.contains(item)) this.show(item)
  }

  focusOut(event) {
    if (!this.current) return
    if (event.relatedTarget && this.current.contains(event.relatedTarget)) return
    this.scheduleHide()
  }

  show(item) {
    clearTimeout(this.hideTimer)
    this.hideTimer = null
    if (this.current === item) return
    if (this.current) this.hideNow()
    this.current = item
    item.classList.add("is-hovered")
    // Let the menu flip below the bubble when there's no room above it.
    item.querySelector(".msg-bubble")?.dispatchEvent(new CustomEvent("message-hover:shown"))
  }

  scheduleHide() {
    clearTimeout(this.hideTimer)
    this.hideTimer = setTimeout(() => {
      this.hideTimer = null
      if (this.busy(this.current)) return this.scheduleHide()
      this.hideNow()
    }, HIDE_DELAY)
  }

  hideNow() {
    const item = this.current
    this.current = null
    if (!item) return
    item.classList.remove("is-hovered")
  }

  // The reactions pill or the full picker is open, keyboard focus is in the
  // message, or the mouse is back on it: don't take the bar away.
  busy(item) {
    if (!item) return false
    return item.matches(":hover") || item.contains(document.activeElement) ||
      !!item.querySelector(".msg-react-pill:not([hidden]), .fc-reaction-picker:not(.hidden)")
  }
}
