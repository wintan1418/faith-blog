import { Controller } from "@hotwired/stimulus"

// Makes the feed feel liquid (feed/index, on <main>):
//  - Rise: a card arriving from below springs up into place (a little
//    overshoot, then it settles), like a bubble surfacing. Only cards that
//    haven't been seen yet: cards already on screen (at load, or redrawn by
//    a live update) are never hidden and re-shown, so nothing flashes.
//  - Stretch: on phones, while you scroll, cards further from your finger
//    trail slightly behind and spring back when you stop, so the list moves
//    like one elastic sheet (the iMessage feel). A few pixels at most.
//  - Squish: pressing a card dips it a touch; letting go bounces it back.
//    Tapping a button in a card gives the button a small pop.
//  - Touch light: a press sends a soft ring of light out from the finger.
//  - Like bubbles: liking a breath lets a few glass bubbles float up.
//  - Double-tap: double-tapping a breath (not its photos or buttons) likes
//    it through its real Like button, with a glass heart where you tapped.
//  - Photo depth: single photos drift a little slower than their card.
//  - Pull to refresh: on a phone browser, pulling down at the top swells a
//    green drop that snaps free and reloads the feed. Not in the apps,
//    which have their own pull-to-refresh.
// Transforms only, visible cards only, and nothing at all under
// prefers-reduced-motion.
const SPRING = springEasing(0.52, 30)
const SOFT = springEasing(0.7, 22)
// The feed's stream, and any other list of breaths marked .lf-list
// (profile, Room, Page, saved).
const ITEMS = ".eg-stream > *, .lf-list > *"
const MAX_LAG = 16
const PRESS_DELAY = 90

export default class extends Controller {
  // Pull to refresh belongs to the feed; other lists keep the rest.
  static values = { pull: { type: Boolean, default: true } }

  connect() {
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return
    this.seen = new WeakSet()
    this.visible = new Set()
    this.lag = new Map() // card -> { y, v }
    this.touchY = null
    this.lastScroll = window.scrollY
    this.reported = new WeakSet()

    // Fires a little before a card reaches the bottom edge, so its rise
    // starts while it is still off screen.
    this.watch = new IntersectionObserver((entries) => this.onIntersect(entries), { rootMargin: "0px 0px 80px 0px" })
    this.track = new IntersectionObserver((entries) => {
      entries.forEach(e => e.isIntersecting ? this.visible.add(e.target) : this.forget(e.target))
    }, { rootMargin: "120px 0px" })
    this.observeAll()
    // New cards (infinite scroll, live updates): look once per frame at most.
    this.mutations = new MutationObserver(() => {
      if (!this.mutationFrame) this.mutationFrame = requestAnimationFrame(() => { this.mutationFrame = null; this.observeAll() })
    })
    this.mutations.observe(this.element, { childList: true, subtree: true })

    this.elastic = window.matchMedia("(pointer: coarse)").matches
    this.onScroll = () => this.scrolled()
    this.onTouch = (e) => { this.touchY = e.touches[0]?.clientY ?? null }
    this.onTouchEnd = () => { this.touchY = null }
    window.addEventListener("scroll", this.onScroll, { passive: true })
    window.addEventListener("touchstart", this.onTouch, { passive: true })
    window.addEventListener("touchmove", this.onTouch, { passive: true })
    window.addEventListener("touchend", this.onTouchEnd, { passive: true })

    this.onDown = (e) => this.pressStart(e)
    this.onUp = () => this.pressEnd()
    this.onClick = (e) => this.pop(e)
    this.element.addEventListener("pointerdown", this.onDown, { passive: true })
    window.addEventListener("pointerup", this.onUp, { passive: true })
    window.addEventListener("pointercancel", this.onUp, { passive: true })
    this.element.addEventListener("click", this.onClick, true)

    this.onTapUp = (e) => this.doubleTap(e)
    this.element.addEventListener("pointerup", this.onTapUp, { passive: true })
    this.onDepth = () => { if (!this.depthFrame) this.depthFrame = requestAnimationFrame(() => this.depth()) }

    this.canPull = this.pullValue && this.elastic && !document.body.classList.contains("hotwire-native")
    if (this.canPull) {
      this.onPullStart = (e) => this.pullStart(e)
      this.onPullMove = (e) => this.pullMove(e)
      this.onPullEnd = () => this.pullEnd()
      window.addEventListener("touchstart", this.onPullStart, { passive: true })
      window.addEventListener("touchmove", this.onPullMove, { passive: false })
      window.addEventListener("touchend", this.onPullEnd, { passive: true })
      window.addEventListener("touchcancel", this.onPullEnd, { passive: true })
    }
  }

  disconnect() {
    this.watch?.disconnect()
    this.track?.disconnect()
    this.mutations?.disconnect()
    cancelAnimationFrame(this.mutationFrame)
    cancelAnimationFrame(this.frame)
    clearTimeout(this.pressTimer)
    window.removeEventListener("scroll", this.onScroll)
    window.removeEventListener("touchstart", this.onTouch)
    window.removeEventListener("touchmove", this.onTouch)
    window.removeEventListener("touchend", this.onTouchEnd)
    window.removeEventListener("pointerup", this.onUp)
    window.removeEventListener("pointercancel", this.onUp)
    this.element.removeEventListener("pointerdown", this.onDown)
    this.element.removeEventListener("click", this.onClick, true)
    this.lag?.forEach((_, card) => card.style.removeProperty("translate"))
    this.element.removeEventListener("pointerup", this.onTapUp)
    cancelAnimationFrame(this.depthFrame)
    if (this.canPull) {
      window.removeEventListener("touchstart", this.onPullStart)
      window.removeEventListener("touchmove", this.onPullMove)
      window.removeEventListener("touchend", this.onPullEnd)
      window.removeEventListener("touchcancel", this.onPullEnd)
    }
    this.drop?.remove()
    this.element.style.removeProperty("transform")
  }

  observeAll() {
    this.element.querySelectorAll(ITEMS).forEach((card) => {
      if (card.dataset.liquid) return
      card.dataset.liquid = "1"
      this.watch.observe(card)
      this.track.observe(card)
    })
  }

  // ── Rise ────────────────────────────────────────────────────────────
  onIntersect(entries) {
    entries.forEach((entry) => {
      const card = entry.target
      // The first report on a card says where it was when we started
      // watching it. On screen already (at load, or redrawn by a live
      // update) means it has been painted: never hide it to replay a rise.
      const first = !this.reported.has(card)
      this.reported.add(card)
      if (!entry.isIntersecting) return
      this.watch.unobserve(card)
      if (first || this.seen.has(card)) return
      this.seen.add(card)

      const height = entry.rootBounds?.height || window.innerHeight
      const top = entry.boundingClientRect.top
      // Already well on screen (a live update redrew it, or a fast fling
      // carried it in before this ran): leave it be.
      if (top < height * 0.7) return
      // Still below the edge: it can fade in too. Partly in view already:
      // move only, never hide something that's been seen.
      const frames = top >= height
        ? [{ transform: "translateY(26px) scale(0.965)", opacity: 0 }, { transform: "none", opacity: 1 }]
        : [{ transform: "translateY(18px) scale(0.98)" }, { transform: "none" }]
      card.animate(frames, { duration: 720, easing: SPRING })
    })
  }

  // ── Stretch ─────────────────────────────────────────────────────────
  scrolled() {
    this.onDepth()
    const y = window.scrollY
    const delta = y - this.lastScroll
    this.lastScroll = y
    if (!this.elastic || !delta || Math.abs(delta) > 400) return
    const anchor = this.touchY ?? window.innerHeight / 2
    const height = window.innerHeight
    this.visible.forEach((card) => {
      const rect = card.getBoundingClientRect()
      const centre = rect.top + rect.height / 2
      const far = Math.min(Math.abs(centre - anchor) / height, 1)
      const state = this.lag.get(card) || { y: 0, v: 0 }
      // The content moved by -delta; a card trails by a share of that.
      state.y = clamp(state.y + delta * far * 0.16, -MAX_LAG, MAX_LAG)
      this.lag.set(card, state)
    })
    if (!this.frame) this.frame = requestAnimationFrame((t) => this.settle(t))
  }

  settle(now) {
    const dt = Math.min((now - (this.lastFrame || now)) / 1000 || 1 / 60, 1 / 30)
    this.lastFrame = now
    let moving = false
    this.lag.forEach((state, card) => {
      // A gently under-damped spring back to rest.
      const force = -320 * state.y - 24 * state.v
      state.v += force * dt
      state.y += state.v * dt
      if (Math.abs(state.y) < 0.15 && Math.abs(state.v) < 2) {
        card.style.removeProperty("translate")
        this.lag.delete(card)
        return
      }
      moving = true
      card.style.translate = `0 ${state.y.toFixed(2)}px`
    })
    this.frame = moving ? requestAnimationFrame((t) => this.settle(t)) : null
    if (!moving) this.lastFrame = null
  }

  forget(card) {
    this.visible.delete(card)
    if (this.lag.delete(card)) card.style.removeProperty("translate")
  }

  // ── Squish and pop ──────────────────────────────────────────────────
  pressStart(event) {
    const card = event.target.closest?.(ITEMS)
    if (!card || event.target.closest("button, a, input, textarea, select, video, audio")) return
    this.light(card, event)
    const startScroll = window.scrollY
    clearTimeout(this.pressTimer)
    this.pressTimer = setTimeout(() => {
      if (Math.abs(window.scrollY - startScroll) > 2) return
      this.pressed = card
      this.pressAnim = card.animate([{ transform: "none" }, { transform: "scale(0.985)" }],
        { duration: 160, easing: "cubic-bezier(.3,.7,.4,1)", fill: "forwards" })
    }, PRESS_DELAY)
  }

  pressEnd() {
    clearTimeout(this.pressTimer)
    const card = this.pressed
    if (!card) return
    this.pressed = null
    this.pressAnim?.cancel()
    card.animate([{ transform: "scale(0.985)" }, { transform: "none" }], { duration: 560, easing: SPRING })
  }

  pop(event) {
    const button = event.target.closest?.("button, [role=button]")
    if (!button || !button.closest(ITEMS) || button.closest("dialog, form[data-turbo-confirm]")) return
    if (button.matches(".fc-react-btn") && !button.classList.contains("is-mine")) this.bubbles(button)
    button.animate([
      { transform: "scale(1)" }, { transform: "scale(0.86)", offset: 0.25 }, { transform: "scale(1)" }
    ], { duration: 520, easing: SOFT })
  }

  // ── Touch light ─────────────────────────────────────────────────────
  light(card, event) {
    let layer = card.querySelector(":scope > .lf-light")
    if (!layer) {
      layer = document.createElement("span")
      layer.className = "lf-light"
      layer.setAttribute("aria-hidden", "true")
      card.append(layer)
    }
    const box = card.getBoundingClientRect()
    const ring = document.createElement("span")
    ring.className = "lf-ring"
    ring.style.left = `${event.clientX - box.left}px`
    ring.style.top = `${event.clientY - box.top}px`
    layer.append(ring)
    const grow = Math.hypot(box.width, box.height) / 10
    ring.animate([{ transform: "scale(0)", opacity: 1 }, { transform: `scale(${grow})`, opacity: 0 }],
      { duration: 900, easing: "cubic-bezier(.2,.7,.3,1)" }).onfinish = () => ring.remove()
  }

  // ── Like bubbles ────────────────────────────────────────────────────
  bubbles(button) {
    const box = button.getBoundingClientRect()
    for (let i = 0; i < 7; i++) {
      const bubble = document.createElement("span")
      bubble.className = "lf-bubble"
      bubble.setAttribute("aria-hidden", "true")
      bubble.style.setProperty("--s", `${6 + Math.random() * 10}px`)
      bubble.style.left = `${box.left + box.width * (0.25 + Math.random() * 0.5)}px`
      bubble.style.top = `${box.top + box.height / 2}px`
      document.body.append(bubble)
      const rise = 60 + Math.random() * 80, sway = (Math.random() - 0.5) * 40
      bubble.animate([
        { transform: "translate(0, 0) scale(.3)", opacity: 0 },
        { transform: `translate(${sway * 0.4}px, ${-rise * 0.35}px) scale(1)`, opacity: 1, offset: 0.25 },
        { transform: `translate(${-sway * 0.3}px, ${-rise * 0.7}px) scale(1)`, opacity: 0.9, offset: 0.7 },
        { transform: `translate(${sway}px, ${-rise}px) scale(1.35)`, opacity: 0 }
      ], { duration: 900 + Math.random() * 600, delay: i * 40, easing: "cubic-bezier(.3,.6,.4,1)", fill: "backwards" })
        .onfinish = () => bubble.remove()
    }
  }

  // ── Double-tap to like ──────────────────────────────────────────────
  doubleTap(event) {
    if (event.pointerType !== "touch") return
    const card = event.target.closest?.("article.eg-post")
    if (!card || event.target.closest("button, a, input, textarea, select, video, audio, img, .fc-breath-media-grid")) return
    const now = performance.now()
    const last = this.lastTap
    if (last && last.card === card && now - last.t < 320 && Math.hypot(event.clientX - last.x, event.clientY - last.y) < 30) {
      this.lastTap = null
      this.heart(event.clientX, event.clientY)
      const like = card.querySelector(".fc-react-btn")
      if (like && !like.classList.contains("is-mine")) like.click()
    } else {
      this.lastTap = { card, t: now, x: event.clientX, y: event.clientY }
    }
  }

  heart(x, y) {
    const heart = document.createElement("span")
    heart.className = "lf-heart"
    heart.setAttribute("aria-hidden", "true")
    heart.innerHTML = '<svg viewBox="0 0 24 24"><defs><linearGradient id="lf-heart-fill" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#8ef0bd"/><stop offset="1" stop-color="#0e8a57"/></linearGradient></defs><path d="M12 21s-7-4.4-7-10a4 4 0 0 1 7-2.6A4 4 0 0 1 19 11c0 5.6-7 10-7 10z" fill="url(#lf-heart-fill)" stroke="#fff" stroke-width="1"/><ellipse cx="9" cy="9" rx="2" ry="1.2" fill="#fff" opacity=".7"/></svg>'
    heart.style.left = `${x}px`
    heart.style.top = `${y}px`
    document.body.append(heart)
    heart.animate([
      { transform: "scale(0) rotate(-12deg)", opacity: 1 },
      { transform: "scale(1.25) rotate(6deg)", opacity: 1, offset: 0.3 },
      { transform: "scale(1) rotate(0)", opacity: 1, offset: 0.55 },
      { transform: "translateY(-60px) scale(.7)", opacity: 0 }
    ], { duration: 1000, easing: "cubic-bezier(.3,.6,.4,1)" }).onfinish = () => heart.remove()
  }

  // ── Photo depth ─────────────────────────────────────────────────────
  depth() {
    this.depthFrame = null
    const mid = window.innerHeight / 2
    this.visible.forEach((card) => {
      const img = card.querySelector(".fc-breath-media-grid.is-1:not(.is-strip) .fc-breath-media-image")
      if (!img) return
      const box = img.parentElement.getBoundingClientRect()
      const off = (box.top + box.height / 2 - mid) / window.innerHeight
      img.style.transform = `translateY(${(off * -18).toFixed(1)}px) scale(1.08)`
    })
  }

  // ── Pull to refresh ─────────────────────────────────────────────────
  pullStart(event) {
    if (window.scrollY > 0 || document.querySelector("dialog[open]")) return
    this.pull = { y0: event.touches[0].clientY, d: 0 }
  }

  pullMove(event) {
    if (!this.pull) return
    const raw = event.touches[0].clientY - this.pull.y0
    if (raw <= 0 || window.scrollY > 0) { this.pullReset(); return }
    if (event.cancelable) event.preventDefault()
    const d = Math.min(raw * 0.5, 120)
    this.pull.d = d
    this.element.style.transform = `translateY(${d}px)`
    const drop = this.dropEl()
    const k = Math.min(d / 80, 1)
    const stretch = d > 60 ? (d - 60) / 90 : 0
    drop.style.scale = `${0.4 + k * 0.6} ${0.4 + k * 0.6 + stretch}`
    drop.style.translate = `0 ${d * 0.35}px`
  }

  pullEnd() {
    if (!this.pull) return
    const d = this.pull.d
    this.pull = null
    if (!d) return
    this.element.animate([{ transform: `translateY(${d}px)` }, { transform: "none" }], { duration: 600, easing: SPRING })
    this.element.style.removeProperty("transform")
    const drop = this.dropEl()
    if (d > 70) {
      drop.style.scale = ""
      drop.style.translate = ""
      drop.classList.add("is-going")
      setTimeout(() => {
        if (window.Turbo) window.Turbo.visit(window.location.href, { action: "replace" })
        else window.location.reload()
      }, 520)
    } else {
      this.pullReset()
    }
  }

  pullReset() {
    if (this.pull) this.pull.d = 0
    this.element.style.removeProperty("transform")
    if (this.drop) { this.drop.style.scale = "0"; this.drop.style.translate = "" }
  }

  dropEl() {
    if (!this.drop) {
      this.drop = document.createElement("span")
      this.drop.className = "lf-drop"
      this.drop.setAttribute("aria-hidden", "true")
      const header = document.querySelector("body > header, .fc-topbar, .fc-header")
      this.drop.style.top = `${Math.max(header?.getBoundingClientRect().bottom || 0, 12) + 10}px`
      document.body.append(this.drop)
    }
    return this.drop
  }
}

function clamp(n, lo, hi) { return Math.max(lo, Math.min(hi, n)) }

// A damped spring as a CSS linear() easing (overshoots, then settles).
function springEasing(damping, stiffness) {
  const w = Math.sqrt(stiffness), wd = w * Math.sqrt(1 - damping * damping)
  const points = []
  const total = 4.8 / (damping * w) // long enough to settle
  for (let i = 0; i <= 40; i++) {
    const t = (i / 40) * total
    const x = 1 - Math.exp(-damping * w * t) * (Math.cos(wd * t) + (damping * w / wd) * Math.sin(wd * t))
    points.push(x.toFixed(4))
  }
  points[points.length - 1] = "1"
  return CSS.supports("transition-timing-function", "linear(0, 1)") ? `linear(${points.join(", ")})` : "cubic-bezier(.2,1.25,.4,1)"
}
