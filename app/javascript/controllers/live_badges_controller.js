import { Controller } from "@hotwired/stimulus"

// Keeps the Messages and Notifications badges current without a refresh.
// The server replaces this element with fresh numbers when a message arrives or
// something is read; when the page comes back into view (phone unlocked, app
// reopened) it asks for the numbers again, since it may have missed updates.
//
// Pages Turbo saved earlier come back with the numbers they had when they were
// saved (go back after reading a chat and the old count was on the badge
// again). So the latest numbers this browser has seen are remembered here, put
// on a saved page the moment it is shown, and then checked with the server.
//
// Other code that reads something can say so right away, without waiting for
// the server: window.dispatchEvent(new CustomEvent("badges:update", { detail })),
// where detail is { notifications: 0 } to set a number or
// { notificationsBy: -1 } to change it (the same for messages).
let known = null      // { messages, notifications }: the latest numbers seen
let restoring = false // the page being shown is a saved copy, not a fresh one

// Also kept in the browser's storage: each tab of the phone apps is a separate
// web view with its own copy of this script, and they share that storage.
const KEY = "brethreign:badges"
const remember = (messages, notifications) => {
  known = { messages, notifications }
  try { localStorage.setItem(KEY, JSON.stringify(known)) } catch (_) { /* private mode: this page's own memory still works */ }
}
const recall = () => {
  try {
    const stored = JSON.parse(localStorage.getItem(KEY) || "null")
    if (stored && Number.isFinite(stored.messages) && Number.isFinite(stored.notifications)) return stored
  } catch (_) { /* fall through */ }
  return known
}

document.addEventListener("turbo:visit", (event) => { restoring = event.detail?.action === "restore" })

export default class extends Controller {
  static values = { messages: Number, notifications: Number, url: String }

  connect() {
    const restored = restoring
    const saved = restored || document.documentElement.hasAttribute("data-turbo-preview")
    restoring = false
    const latest = saved ? recall() : null
    if (latest) {
      this.messagesValue = latest.messages
      this.notificationsValue = latest.notifications
    }
    this.apply()
    if (restored) this.refresh() // a preview is followed by the fresh page anyway

    this.onVisible = () => { if (document.visibilityState === "visible") this.refresh() }
    this.onUpdate = (event) => this.update(event.detail || {})
    document.addEventListener("visibilitychange", this.onVisible)
    window.addEventListener("pageshow", this.onVisible)
    window.addEventListener("badges:update", this.onUpdate)
  }

  disconnect() {
    document.removeEventListener("visibilitychange", this.onVisible)
    window.removeEventListener("pageshow", this.onVisible)
    window.removeEventListener("badges:update", this.onUpdate)
  }

  // Something on this page was just read (or the server told a page script the new numbers).
  update({ messages, notifications, messagesBy, notificationsBy }) {
    const whole = (n) => Math.max(0, Math.round(Number(n)) || 0)
    if (messages != null) this.messagesValue = whole(messages)
    if (notifications != null) this.notificationsValue = whole(notifications)
    if (messagesBy) this.messagesValue = whole(this.messagesValue + messagesBy)
    if (notificationsBy) this.notificationsValue = whole(this.notificationsValue + notificationsBy)
    this.apply()
  }

  async refresh() {
    try {
      const res = await fetch(this.urlValue, { headers: { Accept: "application/json" }, credentials: "same-origin" })
      if (!res.ok) return
      const { messages, notifications } = await res.json()
      const changed = messages !== this.messagesValue
      this.messagesValue = messages
      this.notificationsValue = notifications
      this.apply()
      // The inbox list itself may be stale too: its rows catch up in place
      // (inbox-refresh). Reloading the whole page here re-drew it and jumped
      // the scroll, just as someone came back to the list to scroll it.
      if (changed && document.getElementById("msg_rows")) {
        window.dispatchEvent(new CustomEvent("inbox:stale"))
      }
    } catch (_) { /* offline: keep what we have */ }
  }

  apply() {
    remember(this.messagesValue, this.notificationsValue)
    this.setBadge(".fc-nav-inbox", this.messagesValue, "Messages", "unread")
    this.setBadge(".fc-nav-notifications", this.notificationsValue, "Notifications", "new")
    this.setInline(".fc-menu-inbox", this.messagesValue)
    const body = document.body
    if ("nativeUnreadMessages" in body.dataset) body.dataset.nativeUnreadMessages = String(this.messagesValue)
    if ("nativeUnreadNotifications" in body.dataset) body.dataset.nativeUnreadNotifications = String(this.notificationsValue)
    // For anything else showing the numbers (the desktop Messages chip).
    window.dispatchEvent(new CustomEvent("badges:applied", { detail: { messages: this.messagesValue, notifications: this.notificationsValue } }))
  }

  setBadge(selector, count, label, word) {
    document.querySelectorAll(selector).forEach(button => {
      let badge = button.querySelector(".fc-count-badge")
      if (count > 0) {
        if (!badge) {
          badge = document.createElement("span")
          badge.className = "fc-count-badge eg-badge"
          badge.setAttribute("aria-hidden", "true")
          button.appendChild(badge)
        }
        badge.textContent = count > 99 ? "99+" : String(count)
        button.setAttribute("aria-label", `${label}, ${count} ${word}`)
      } else {
        badge?.remove()
        button.setAttribute("aria-label", label)
      }
    })
  }

  // The count beside a menu row (the account menu's Inbox line).
  setInline(selector, count) {
    document.querySelectorAll(selector).forEach(row => {
      let badge = row.querySelector(".fc-count-badge")
      if (count > 0) {
        if (!badge) {
          badge = document.createElement("span")
          badge.className = "fc-count-badge eg-badge is-inline"
          row.appendChild(badge)
        }
        badge.textContent = count > 99 ? "99+" : String(count)
      } else {
        badge?.remove()
      }
    })
  }
}
