import { Controller } from "@hotwired/stimulus"

// X-style profile card: rest the mouse on someone's photo or name (any link
// to /u/<username>) and a small card with their profile pops up beside it.
// Computers with a mouse only; on touch screens a tap still opens the profile.
const POINTER = "(hover: hover) and (pointer: fine)"
const PROFILE_LINK = /^\/u\/([^/?#]+)\/?$/
const OPEN_DELAY = 450
const CLOSE_DELAY = 250
const CACHE_MS = 60_000

export default class extends Controller {
  connect() {
    this.cache = new Map()
    this.media = window.matchMedia(POINTER)
    this.over = this.over.bind(this)
    this.out = this.out.bind(this)
    this.hide = this.hide.bind(this)
    document.addEventListener("mouseover", this.over)
    document.addEventListener("mouseout", this.out)
    document.addEventListener("turbo:before-cache", this.hide)
    document.addEventListener("turbo:visit", this.hide)
    window.addEventListener("scroll", this.hide, { passive: true })
  }

  disconnect() {
    document.removeEventListener("mouseover", this.over)
    document.removeEventListener("mouseout", this.out)
    document.removeEventListener("turbo:before-cache", this.hide)
    document.removeEventListener("turbo:visit", this.hide)
    window.removeEventListener("scroll", this.hide)
    this.clearTimers()
  }

  // A profile link under the mouse: open after a short pause.
  over(event) {
    if (!this.media.matches) return
    const link = this.profileLink(event.target)
    if (!link || this.element.contains(link)) return
    if (link === this.anchor) { clearTimeout(this.closeTimer); return }

    this.clearTimers()
    const username = decodeURIComponent(link.pathname.match(PROFILE_LINK)[1])
    this.openTimer = setTimeout(() => this.open(link, username), OPEN_DELAY)
  }

  out(event) {
    const link = this.profileLink(event.target)
    if (!link || link.contains(event.relatedTarget)) return
    clearTimeout(this.openTimer)
    if (link === this.anchor) this.leave()
  }

  stay() { clearTimeout(this.closeTimer) }

  leave() {
    clearTimeout(this.closeTimer)
    this.closeTimer = setTimeout(this.hide, CLOSE_DELAY)
  }

  hide() {
    this.clearTimers()
    this.anchor = null
    this.element.hidden = true
    this.element.classList.remove("is-open")
  }

  async open(link, username) {
    const html = await this.load(username)
    if (!html || !link.isConnected) return
    this.anchor = link
    this.element.innerHTML = html
    this.element.hidden = false
    this.place(link)
    requestAnimationFrame(() => this.element.classList.add("is-open"))
  }

  async load(username) {
    const hit = this.cache.get(username)
    if (hit && Date.now() - hit.at < CACHE_MS) return hit.html
    try {
      const response = await fetch(`/u/${encodeURIComponent(username)}/peek`, {
        headers: { Accept: "text/html" }, credentials: "same-origin"
      })
      const html = response.status === 200 ? await response.text() : ""
      this.cache.set(username, { html, at: Date.now() })
      return html
    } catch {
      return ""
    }
  }

  // Below the link, or above it when there's no room; kept inside the window.
  place(link) {
    const gap = 8
    const margin = 12
    const rect = link.getBoundingClientRect()
    const card = this.element.getBoundingClientRect()
    let top = rect.bottom + gap
    if (top + card.height > window.innerHeight - margin && rect.top - gap - card.height > margin) {
      top = rect.top - gap - card.height
    }
    let left = rect.left + rect.width / 2 - card.width / 2
    left = Math.max(margin, Math.min(left, window.innerWidth - card.width - margin))
    this.element.style.top = `${Math.round(top)}px`
    this.element.style.left = `${Math.round(left)}px`
  }

  profileLink(node) {
    const link = node instanceof Element ? node.closest("a[href]") : null
    if (!link || link.origin !== window.location.origin) return null
    return PROFILE_LINK.test(link.pathname) ? link : null
  }

  clearTimers() {
    clearTimeout(this.openTimer)
    clearTimeout(this.closeTimer)
  }
}
