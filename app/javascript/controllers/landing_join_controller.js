import { Controller } from "@hotwired/stimulus"

// The welcome page's ways in:
// - counts what visitors tap (Join, Google, the pop-up…) as "Landing: …" events
// - on phones, a Join bar pinned to the bottom once the hero's buttons scroll away
// - after ~10 seconds (or half way down the page), a gentle pop-up inviting them
//   to join or get the app. At most once a week, never after they've started
//   joining, and "Not now" or Escape closes it.
const SNOOZE_KEY = "lp:prompt-snooze-until"
const JOINING_KEY = "lp:joining"
const DELAY_MS = 10000
const WEEK_MS = 7 * 24 * 60 * 60 * 1000

const store = {
  get(key) { try { return window.localStorage.getItem(key) } catch { return null } },
  set(key, value) { try { window.localStorage.setItem(key, value) } catch { /* private mode: fine */ } }
}

export default class extends Controller {
  static targets = ["hero", "sticky", "prompt", "appLink", "appLabel"]
  static values = { trackUrl: String }

  connect() {
    this.labelApp()
    this.watchHero()
    if (this.promptAllowed()) {
      this.timer = setTimeout(() => this.openPrompt(), DELAY_MS)
      this.onScroll = () => {
        const doc = document.documentElement
        if ((window.scrollY + window.innerHeight) / doc.scrollHeight > 0.5) this.openPrompt()
      }
      window.addEventListener("scroll", this.onScroll, { passive: true })
    }
    this.onKey = (e) => { if (e.key === "Escape" && this.isOpen) this.dismiss() }
    document.addEventListener("keydown", this.onKey)
  }

  disconnect() {
    clearTimeout(this.timer)
    this.observer?.disconnect()
    if (this.onScroll) window.removeEventListener("scroll", this.onScroll)
    document.removeEventListener("keydown", this.onKey)
  }

  // ---- taps ----
  track(event) {
    const name = event.params?.event
    if (!name) return
    if (/join|google|app/.test(name)) store.set(JOINING_KEY, "1")
    this.send(name, event.params?.label)
  }

  send(name, label = "") {
    if (!this.trackUrlValue) return
    const body = new URLSearchParams({ event: name, label: label || "" })
    try {
      fetch(this.trackUrlValue, { method: "POST", body, keepalive: true, credentials: "same-origin" }).catch(() => {})
    } catch { /* never block the tap */ }
  }

  // ---- pinned Join bar (phones) ----
  watchHero() {
    if (!this.hasHeroTarget || !this.hasStickyTarget || !("IntersectionObserver" in window)) return
    this.observer = new IntersectionObserver(([entry]) => {
      this.heroGone = !entry.isIntersecting && entry.boundingClientRect.top < 0
      this.syncSticky()
    })
    this.observer.observe(this.heroTarget)
  }

  syncSticky() {
    if (!this.hasStickyTarget) return
    this.stickyTarget.hidden = !this.heroGone || this.isOpen
  }

  // ---- the pop-up ----
  promptAllowed() {
    if (!this.hasPromptTarget || store.get(JOINING_KEY)) return false
    const until = Number(store.get(SNOOZE_KEY) || 0)
    return !(until && Date.now() < until)
  }

  openPrompt() {
    if (this.isOpen || this.shown || !this.promptAllowed()) return
    clearTimeout(this.timer)
    if (this.onScroll) window.removeEventListener("scroll", this.onScroll)
    this.shown = true
    this.isOpen = true
    this.lastFocus = document.activeElement
    this.promptTarget.hidden = false
    requestAnimationFrame(() => this.promptTarget.classList.add("is-open"))
    this.promptTarget.querySelector("a, button:not(.lp-prompt-close)")?.focus({ preventScroll: true })
    this.syncSticky()
    this.send("prompt_shown")
  }

  dismiss() {
    if (!this.isOpen) return
    this.isOpen = false
    store.set(SNOOZE_KEY, String(Date.now() + WEEK_MS))
    this.promptTarget.classList.remove("is-open")
    setTimeout(() => { this.promptTarget.hidden = true }, 250)
    this.lastFocus?.focus?.({ preventScroll: true })
    this.syncSticky()
    this.send("prompt_dismiss")
  }

  // "Or get the Android app" / "Or get the iPhone app" for the phone in hand.
  labelApp() {
    if (!this.hasAppLabelTarget) return
    const ua = navigator.userAgent
    if (/Android/i.test(ua)) this.appLabelTarget.textContent = "Or get the Android app"
    else if (/iPhone|iPad|iPod/i.test(ua)) this.appLabelTarget.textContent = "Or get the iPhone app"
    else this.appLabelTarget.textContent = "Or get the app for your phone"
  }
}
