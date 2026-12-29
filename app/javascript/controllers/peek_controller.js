import { Controller } from "@hotwired/stimulus"

// X-style profile card in frosted glass: rest the mouse on someone's photo or
// name (any link to /u/<username>) and their Brethren Card blooms out of
// their photo. It tilts towards the pointer and flips to "What we share".
// On a phone's browser, press and hold the name or photo instead: the card
// opens as a sheet in the middle; tap outside it or its close button to put
// it away. A normal tap still opens the profile. Not in the apps (the layout
// leaves the card out there). Looks: peek_card.css and peek_glass.css.
const POINTER = "(hover: hover) and (pointer: fine)"
const CALM = "(prefers-reduced-motion: reduce)"
const PROFILE_LINK = /^\/u\/([^/?#]+)\/?$/
const OPEN_DELAY = 450
const HOLD_DELAY = 450
const HOLD_SLOP = 10
const CLOSE_DELAY = 250
const CACHE_MS = 60_000
const MARGIN = 12
const GAP = 8
const TILT_X = 7
const TILT_Y = 9
const FLIP_HALF = 220

export default class extends Controller {
  static targets = ["glass", "front", "back", "avatar"]

  connect() {
    this.cache = new Map()
    this.media = window.matchMedia(POINTER)
    this.calm = window.matchMedia(CALM)
    for (const name of ["over", "out", "hide", "press", "drag", "release", "click", "menu", "key"]) {
      this[name] = this[name].bind(this)
    }
    document.addEventListener("mouseover", this.over)
    document.addEventListener("mouseout", this.out)
    document.addEventListener("touchstart", this.press, { passive: true })
    document.addEventListener("touchmove", this.drag, { passive: true })
    document.addEventListener("touchend", this.release)
    document.addEventListener("touchcancel", this.release)
    document.addEventListener("click", this.click, true)
    document.addEventListener("contextmenu", this.menu, true)
    document.addEventListener("keydown", this.key)
    document.addEventListener("turbo:before-cache", this.hide)
    document.addEventListener("turbo:visit", this.hide)
    window.addEventListener("scroll", this.hide, { passive: true })
  }

  disconnect() {
    document.removeEventListener("mouseover", this.over)
    document.removeEventListener("mouseout", this.out)
    document.removeEventListener("touchstart", this.press)
    document.removeEventListener("touchmove", this.drag)
    document.removeEventListener("touchend", this.release)
    document.removeEventListener("touchcancel", this.release)
    document.removeEventListener("click", this.click, true)
    document.removeEventListener("contextmenu", this.menu, true)
    document.removeEventListener("keydown", this.key)
    document.removeEventListener("turbo:before-cache", this.hide)
    document.removeEventListener("turbo:visit", this.hide)
    window.removeEventListener("scroll", this.hide)
    this.clearTimers()
  }

  // ── Mouse: hover a profile link, open after a short pause ────────────

  over(event) {
    if (!this.media.matches || this.sheet) return
    const link = this.profileLink(event.target)
    if (!link || this.element.contains(link)) return
    if (link === this.anchor) { clearTimeout(this.closeTimer); return }

    this.clearTimers()
    this.openTimer = setTimeout(() => this.open(link), OPEN_DELAY)
  }

  out(event) {
    const link = this.profileLink(event.target)
    if (!link || link.contains(event.relatedTarget)) return
    clearTimeout(this.openTimer)
    if (link === this.anchor && !this.sheet) this.leave()
  }

  stay() {
    this.leftWhileFlipping = false
    clearTimeout(this.closeTimer)
  }

  leave() {
    if (this.sheet) return
    // Edge-on halfway through a flip, the card is briefly not under the
    // mouse at all; decide once it has turned back.
    if (this.flipping) { this.leftWhileFlipping = true; return }
    this.untilt()
    clearTimeout(this.closeTimer)
    this.closeTimer = setTimeout(this.hide, CLOSE_DELAY)
  }

  // ── Touch: press and hold a profile link ─────────────────────────────

  press(event) {
    if (event.touches.length !== 1) return this.cancelHold()
    const link = this.profileLink(event.target)
    if (!link || this.element.contains(link)) return

    const touch = event.touches[0]
    this.holdStart = { x: touch.clientX, y: touch.clientY }
    clearTimeout(this.holdTimer)
    this.holdTimer = setTimeout(() => {
      this.holdTimer = null
      this.held = link
      this.open(link, { sheet: true })
    }, HOLD_DELAY)
  }

  drag(event) {
    if (!this.holdTimer || !this.holdStart) return
    const touch = event.touches[0]
    if (Math.hypot(touch.clientX - this.holdStart.x, touch.clientY - this.holdStart.y) > HOLD_SLOP) this.cancelHold()
  }

  // The finger lifts: a hold that opened the card swallows the tap that
  // follows, so the page doesn't go to the profile underneath.
  release() {
    this.cancelHold()
    if (this.held) {
      this.held = null
      this.swallowUntil = Date.now() + 700
    }
  }

  cancelHold() {
    clearTimeout(this.holdTimer)
    this.holdTimer = null
    this.holdStart = null
  }

  click(event) {
    if (this.swallowUntil && Date.now() < this.swallowUntil && this.profileLink(event.target)) {
      event.preventDefault()
      event.stopPropagation()
      this.swallowUntil = 0
      return
    }
    // A tap outside the sheet closes it and does nothing else.
    if (this.sheet && !this.element.hidden && !this.element.contains(event.target)) {
      event.preventDefault()
      event.stopPropagation()
      this.hide()
    }
  }

  // No phone link menu while a hold is opening the card.
  menu(event) {
    if (this.holdTimer || this.held) event.preventDefault()
  }

  key(event) {
    if (event.key === "Escape" && !this.element.hidden) this.hide()
  }

  // ── Open, place, close ───────────────────────────────────────────────

  hide() {
    this.clearTimers()
    this.cancelHold()
    this.anchor = null
    this.sheet = false
    this.flipping = false
    this.leftWhileFlipping = false
    this.element.hidden = true
    this.element.classList.remove("is-open", "is-sheet")
  }

  async open(link, { sheet = false } = {}) {
    const username = decodeURIComponent(link.pathname.match(PROFILE_LINK)[1])
    const html = await this.load(username)
    if (!html || !link.isConnected) return
    this.clearTimers()
    this.anchor = link
    this.sheet = sheet
    this.element.classList.remove("is-open")
    this.element.classList.toggle("is-sheet", sheet)
    this.element.innerHTML = html
    this.element.hidden = false
    this.place(link)
    // A fresh frame, so the bloom starts over each time.
    void this.element.offsetWidth
    this.element.classList.add("is-open")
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

  // The card's own photo sits over the hovered photo, so it grows out of
  // it. A name with no photo: below the name, or above it when there's no
  // room. On a phone: the middle of the screen. Always inside the window.
  place(link) {
    const card = this.element.getBoundingClientRect()
    const own = this.ownAvatarCentre(card)
    const photo = this.photoFor(link)
    const vw = window.innerWidth
    const vh = window.innerHeight
    let left
    let top

    if (this.sheet) {
      left = (vw - card.width) / 2
      top = Math.max(MARGIN, (vh - card.height) / 2)
    } else if (photo) {
      left = photo.x - own.x
      top = photo.y - own.y
    } else {
      const rect = link.getBoundingClientRect()
      top = rect.bottom + GAP
      if (top + card.height > vh - MARGIN && rect.top - GAP - card.height > MARGIN) top = rect.top - GAP - card.height
      left = rect.left + rect.width / 2 - card.width / 2
    }
    left = Math.max(MARGIN, Math.min(left, vw - card.width - MARGIN))
    top = Math.max(MARGIN, Math.min(top, vh - card.height - MARGIN))
    this.element.style.left = `${Math.round(left)}px`
    this.element.style.top = `${Math.round(top)}px`

    // Grow from the photo they pointed at, where it lands on the card.
    const origin = photo
      ? { x: clamp(photo.x - left, 0, card.width), y: clamp(photo.y - top, 0, card.height) }
      : own
    this.element.style.setProperty("--pk-ox", `${Math.round(origin.x)}px`)
    this.element.style.setProperty("--pk-oy", `${Math.round(origin.y)}px`)
  }

  ownAvatarCentre(card) {
    if (!this.hasAvatarTarget) return { x: card.width / 2, y: 0 }
    const r = this.avatarTarget.getBoundingClientRect()
    return { x: r.left - card.left + r.width / 2, y: r.top - card.top + r.height / 2 }
  }

  // The centre of the person's photo: the link itself when it is the
  // photo, or their photo next to the name in the same post or row.
  photoFor(link) {
    const img = this.photoIn(link)
    if (img) return centre(img)

    const row = link.closest("article, li, [data-post-id], .fc-card, .fu-card")
    if (!row) return null
    const linkBox = link.getBoundingClientRect()
    for (const other of row.querySelectorAll("a[href]")) {
      if (other === link || other.pathname !== link.pathname) continue
      const photo = this.photoIn(other)
      if (photo && Math.abs(centre(photo).y - linkBox.top) < 80) return centre(photo)
    }
    return null
  }

  photoIn(link) {
    const img = link.querySelector("img")
    if (img) return img
    const box = link.getBoundingClientRect()
    const round = parseFloat(getComputedStyle(link).borderTopLeftRadius) >= box.width / 4
    return box.width > 0 && box.width <= 96 && Math.abs(box.width - box.height) < 4 && round ? link : null
  }

  // ── Tilt and flip ────────────────────────────────────────────────────

  tilt(event) {
    if (!this.media.matches || this.sheet || this.calm.matches || !this.hasGlassTarget) return
    const r = this.element.getBoundingClientRect()
    const px = (event.clientX - r.left) / r.width
    const py = (event.clientY - r.top) / r.height
    const glass = this.glassTarget
    glass.style.setProperty("--pk-rx", `${((0.5 - py) * TILT_X * 2).toFixed(2)}deg`)
    glass.style.setProperty("--pk-ry", `${((px - 0.5) * TILT_Y * 2).toFixed(2)}deg`)
    glass.style.setProperty("--pk-mx", `${Math.round(px * 100)}%`)
    glass.style.setProperty("--pk-my", `${Math.round(py * 100)}%`)
  }

  untilt() {
    if (!this.hasGlassTarget) return
    this.glassTarget.style.setProperty("--pk-rx", "0deg")
    this.glassTarget.style.setProperty("--pk-ry", "0deg")
  }

  // A quarter turn away, swap the faces, a quarter turn back. Each face is
  // flat (no preserve-3d), so the blur keeps working all the way round.
  flip() {
    if (this.flipping || !this.hasBackTarget) return
    const glass = this.glassTarget
    if (this.calm.matches) return this.swapFaces()

    this.flipping = true
    glass.style.setProperty("--pk-turn", "90deg")
    this.flipTimer = setTimeout(() => {
      glass.classList.add("is-snap")
      glass.style.setProperty("--pk-turn", "-90deg")
      this.swapFaces()
      requestAnimationFrame(() => requestAnimationFrame(() => {
        glass.classList.remove("is-snap")
        glass.style.setProperty("--pk-turn", "0deg")
        this.flipping = false
        if (this.leftWhileFlipping) this.flipTimer = setTimeout(() => this.leaveUnlessHovered(), FLIP_HALF)
      }))
    }, FLIP_HALF)
  }

  leaveUnlessHovered() {
    this.leftWhileFlipping = false
    if (!this.element.matches(":hover")) this.leave()
  }

  swapFaces() {
    const toBack = this.backTarget.hidden
    const before = this.element.getBoundingClientRect()
    this.frontTarget.hidden = toBack
    this.backTarget.hidden = !toBack
    this.settle(before)
    const face = toBack ? this.backTarget : this.frontTarget
    face.querySelector(".pk-flip-btn")?.focus({ preventScroll: true })
  }

  // Each face is its own height, so neither has empty glass. The card's
  // foot stays put (the buttons stay under the mouse that pressed one); on
  // a phone the sheet stays in the middle. Always inside the window.
  settle(before) {
    const height = this.element.offsetHeight
    const vh = window.innerHeight
    let top = this.sheet ? (vh - height) / 2 : before.bottom - height
    top = Math.max(MARGIN, Math.min(top, vh - height - MARGIN))
    this.element.style.top = `${Math.round(top)}px`
  }

  profileLink(node) {
    const link = node instanceof Element ? node.closest("a[href]") : null
    if (!link || link.origin !== window.location.origin) return null
    return PROFILE_LINK.test(link.pathname) ? link : null
  }

  clearTimers() {
    clearTimeout(this.openTimer)
    clearTimeout(this.closeTimer)
    clearTimeout(this.flipTimer)
  }
}

function centre(element) {
  const r = element.getBoundingClientRect()
  return { x: r.left + r.width / 2, y: r.top + r.height / 2 }
}

function clamp(value, min, max) {
  return Math.min(Math.max(value, min), max)
}
