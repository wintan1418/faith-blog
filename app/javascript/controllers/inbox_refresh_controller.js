import { Controller } from "@hotwired/stimulus"

// Keeps the Recent Chats list current when live updates were missed.
//
// New messages move a chat to the top over the live (Action Cable) connection.
// When the phone puts the app in the background that connection drops, so a
// message that arrives meanwhile (the one you got a push for) never reaches the
// list, and the chat was missing until a manual refresh. So: when the inbox
// comes back into view or the connection comes back, fetch the list again and
// swap in the fresh rows. While the live connection is up, new messages arrive
// over it, so the timed check is a slow safety net (every 2 min); only while
// it's down does it check every 30s. (Every 30s regardless re-downloaded the
// whole inbox page on every phone, in every open inbox tab, all day.)
// Long enough for a restored list to settle and a first scroll to start.
const RESTORE_REFRESH_DELAY = 600

// Turbo is showing its saved copy of the page (Back, in the browser and in
// the apps), not a fresh one from the server.
let restoring = false
// A restore with no saved copy loads the page from the server: it is fresh.
let restoredFromServer = false
document.addEventListener("turbo:visit", (event) => {
  restoring = event.detail?.action === "restore"
  restoredFromServer = false
})
document.addEventListener("turbo:before-fetch-request", (event) => {
  if (restoring && event.detail?.url?.pathname === window.location.pathname) restoredFromServer = true
})

// How long the screen must be left alone (no finger on it, no scrolling)
// before rows are updated: never change the list under a moving finger.
const QUIET_MS = 700

export default class extends Controller {
  static values = { every: { type: Number, default: 30000 }, everyLive: { type: Number, default: 120000 } }

  connect() {
    // Shown from Turbo's saved copy (Back from a chat): the list is on screen
    // and scrolls at once; bring it up to date once the page has settled.
    this.restored = restoring && !restoredFromServer
    restoring = false
    if (this.restored) this.restoreTimer = setTimeout(() => this.refresh(), RESTORE_REFRESH_DELAY)
    // Touches and scrolls push row updates back until the screen is still.
    this.touchedAt = 0
    this.onTouch = () => { this.touchedAt = Date.now() }
    window.addEventListener("touchstart", this.onTouch, { passive: true })
    window.addEventListener("touchmove", this.onTouch, { passive: true })
    window.addEventListener("scroll", this.onTouch, { passive: true, capture: true })

    this.hiddenAt = null
    this.onVisibility = () => {
      if (document.hidden) { this.hiddenAt = Date.now(); return }
      if (this.hiddenAt && Date.now() - this.hiddenAt > 2000) this.refresh()
      this.hiddenAt = null
    }
    this.onFocus = () => this.refresh()
    this.onPageShow = (event) => { if (event.persisted) this.refresh() } // back from the page cache, not first load
    this.onStale = () => this.refresh() // live-badges saw the unread count change
    window.addEventListener("inbox:stale", this.onStale)
    document.addEventListener("visibilitychange", this.onVisibility)
    window.addEventListener("pageshow", this.onPageShow)

    // The live stream reconnecting means we may have missed broadcasts.
    const source = this.source = this.element.parentElement?.querySelector("turbo-cable-stream-source")
    if (source) {
      let wasConnected = source.hasAttribute("connected")
      let dropped = false // the first connection after page load isn't a reconnect
      this.observer = new MutationObserver(() => {
        const now = source.hasAttribute("connected")
        if (!now && wasConnected) dropped = true
        if (now && !wasConnected && dropped) this.refresh()
        wasConnected = now
      })
      this.observer.observe(source, { attributes: true, attributeFilter: [ "connected" ] })
    }

    // Live updates change the list too; a fetch started before one must not undo it.
    this.liveChangedAt = 0
    this.listObserver = new MutationObserver(() => { if (!this.swapping) this.liveChangedAt = Date.now() })
    this.listObserver.observe(this.element, { childList: true })

    this.lastAt = this.restored ? 0 : Date.now() // a fresh page needs no check yet
    this.timer = setInterval(() => {
      if (document.hidden) return
      const live = this.source?.hasAttribute("connected")
      if (Date.now() - (this.lastAt || 0) >= (live ? this.everyLiveValue : this.everyValue) - 500) this.refresh()
    }, this.everyValue)
  }

  disconnect() {
    window.removeEventListener("inbox:stale", this.onStale)
    document.removeEventListener("visibilitychange", this.onVisibility)
    window.removeEventListener("pageshow", this.onPageShow)
    this.observer?.disconnect()
    this.listObserver?.disconnect()
    clearInterval(this.timer)
    clearTimeout(this.restoreTimer)
    clearTimeout(this.applyTimer)
    window.removeEventListener("touchstart", this.onTouch)
    window.removeEventListener("touchmove", this.onTouch)
    window.removeEventListener("scroll", this.onTouch, { capture: true })
  }

  // Tapping an unread chat: it is read from this moment, so the row, the
  // "Unread" count and the Messages badge say so now, not once the chat has
  // loaded. (The server marks it read as the chat opens.)
  opened(event) {
    if (event.defaultPrevented || event.button > 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return
    const row = event.target.closest?.(".msg-row.is-unread")
    if (!row || !this.element.contains(row)) return
    row.classList.remove("is-unread")
    row.querySelector(".msg-row-unread")?.remove()
    const count = this.element.parentElement?.querySelector(".msg-filter-count")
    if (count) {
      const left = (parseInt(count.textContent, 10) || 1) - 1
      if (left > 0) count.textContent = String(left)
      else count.remove()
    }
    window.dispatchEvent(new CustomEvent("badges:update", { detail: { messagesBy: -1 } }))
  }

  signature(list) {
    // Order, latest line and read state: a chat read elsewhere loses its
    // unread mark here too.
    return [ ...list.children ].map((row) => {
      const preview = row.querySelector(".msg-row-preview, .msg-row-snippet")?.textContent?.trim() || ""
      return `${row.id}|${preview}|${row.querySelector(".msg-row.is-unread, .msg-row-unread") ? "u" : ""}`
    }).join("\n")
  }

  // Waits for the screen to be left alone, then patches the list.
  applyWhenStill(fresh, startedAt) {
    clearTimeout(this.applyTimer)
    const wait = QUIET_MS - (Date.now() - this.touchedAt)
    if (wait > 0) {
      this.applyTimer = setTimeout(() => this.applyWhenStill(fresh, startedAt), wait)
      return
    }
    if (this.liveChangedAt >= startedAt) return // a live update came in meanwhile
    this.swapping = true
    this.patch(fresh)
    queueMicrotask(() => { this.swapping = false })
  }

  // Only the rows that changed are replaced; the rest are moved into the new
  // order. Replacing the whole list re-drew every chat at once and froze the
  // phone for most of a second right after coming back from a chat.
  patch(fresh) {
    const current = new Map([ ...this.element.children ].map((row) => [ row.id, row ]))
    let before = this.element.firstElementChild
    for (const next of [ ...fresh.children ]) {
      const existing = next.id && current.get(next.id)
      let row = existing
      if (!existing || existing.outerHTML !== next.outerHTML) {
        row = document.importNode(next, true)
        if (existing) {
          existing.replaceWith(row)
          if (before === existing) before = row
        }
      }
      current.delete(next.id)
      if (row !== before) this.element.insertBefore(row, before)
      before = row.nextElementSibling
    }
    current.forEach((row) => row.remove())
  }

  async refresh() {
    if (this.loading || Date.now() - (this.lastAt || 0) < 1000) return
    this.loading = true
    const startedAt = this.lastAt = Date.now()
    try {
      const response = await fetch(window.location.href, { headers: { Accept: "text/html" }, credentials: "same-origin" })
      if (!response.ok) return
      const doc = new DOMParser().parseFromString(await response.text(), "text/html")
      const fresh = doc.getElementById(this.element.id)
      // Swap only when the chats or their order changed, so a row isn't
      // replaced under someone's finger for nothing.
      if (this.liveChangedAt >= startedAt) return // a live update is newer than this fetch
      if (fresh && this.signature(fresh) !== this.signature(this.element)) this.applyWhenStill(fresh, startedAt)
    } catch (_) {
      // Offline or a blip: the next trigger tries again.
    } finally {
      this.loading = false
    }
  }
}
