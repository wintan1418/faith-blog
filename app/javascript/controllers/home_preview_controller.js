import { Controller } from "@hotwired/stimulus"

// Motion for the scroll-story welcome page (home/preview.html.erb). The page
// is complete without this; the controller adds four things:
//   1. scenes arrive as they come into view, and their chapter numbers roll;
//   2. the top bar turns light or dark with the scene underneath it;
//   3. the thin line down the page draws itself as far as you've scrolled;
//   4. on a computer with a mouse or trackpad, scrolling glides.
// Visitors who ask for less motion get 2 only. Touch screens keep their own
// scrolling: nothing here takes it over.
const GLIDE = 0.11          // how much of the remaining distance each frame covers
const DRIFT = 46            // px a phone mock-up drifts across its scene

export default class extends Controller {
  static targets = ["scene", "thread", "drift", "top"]
  static values = { tone: String }

  connect() {
    this.calm = window.matchMedia("(prefers-reduced-motion: reduce)").matches
    this.pointer = window.matchMedia("(hover: hover) and (pointer: fine)").matches

    this.watchTone()
    if (this.calm) return

    this.element.classList.add("hp-live")
    this.watchArrivals()
    this.prepareThread()

    this.onScroll = () => this.requestPaint()
    window.addEventListener("scroll", this.onScroll, { passive: true })
    window.addEventListener("resize", this.onScroll, { passive: true })
    this.paint()

    if (this.pointer) this.startGlide()
  }

  disconnect() {
    this.arrivals?.disconnect()
    this.tones?.disconnect()
    window.removeEventListener("scroll", this.onScroll)
    window.removeEventListener("resize", this.onScroll)
    window.removeEventListener("wheel", this.onWheel)
    cancelAnimationFrame(this.paintFrame)
    cancelAnimationFrame(this.glideFrame)
  }

  // ── 1. Scenes arrive ────────────────────────────────────────────────
  watchArrivals() {
    this.arrivals = new IntersectionObserver((entries) => {
      entries.forEach((entry) => {
        if (!entry.isIntersecting) return
        entry.target.classList.add("is-in")
        this.arrivals.unobserve(entry.target)
      })
    }, { threshold: 0.22 })
    this.sceneTargets.forEach((scene) => this.arrivals.observe(scene))
  }

  // ── 2. The top bar follows the scene under it ───────────────────────
  watchTone() {
    this.tones = new IntersectionObserver((entries) => {
      entries.forEach((entry) => {
        if (entry.isIntersecting) this.element.dataset.tone = entry.target.dataset.tone
      })
    }, { rootMargin: "-40px 0px -92% 0px" })     // a thin band just under the top bar
    this.sceneTargets.forEach((scene) => this.tones.observe(scene))
  }

  // ── 3. The thread draws itself ──────────────────────────────────────
  prepareThread() {
    if (!this.hasThreadTarget) return
    this.threadPath = this.threadTarget.querySelector("path")
    this.threadLength = this.threadPath.getTotalLength()
    this.threadPath.style.strokeDasharray = this.threadLength
    this.threadPath.style.strokeDashoffset = this.threadLength
  }

  requestPaint() {
    if (this.paintFrame) return
    this.paintFrame = requestAnimationFrame(() => { this.paintFrame = null; this.paint() })
  }

  paint() {
    const view = window.innerHeight
    const total = document.documentElement.scrollHeight - view
    // Drawn a little ahead of the bottom of the screen, so the line leads the eye.
    const progress = total > 0 ? Math.min(1, (window.scrollY + view * 0.75) / (total + view * 0.75)) : 1
    if (this.threadPath) this.threadPath.style.strokeDashoffset = this.threadLength * (1 - progress)

    if (!this.pointer) return
    this.driftTargets.forEach((phone) => {
      const box = phone.getBoundingClientRect()
      if (box.bottom < -100 || box.top > view + 100) return
      const centre = (box.top + box.height / 2 - view / 2) / view      // -0.5 … 0.5 across the screen
      phone.classList.add("hp-drifting")
      phone.style.setProperty("--hp-drift", `${(-centre * DRIFT).toFixed(1)}px`)
    })
  }

  // ── 4. Gliding scroll, mouse and trackpad only ──────────────────────
  startGlide() {
    this.goal = window.scrollY
    this.onWheel = (event) => {
      if (event.ctrlKey || event.metaKey || event.defaultPrevented) return        // zooming
      if (Math.abs(event.deltaX) > Math.abs(event.deltaY)) return                 // sideways
      if (this.insideScroller(event.target)) return
      event.preventDefault()
      const step = event.deltaMode === 1 ? event.deltaY * 32 : event.deltaY
      const limit = document.documentElement.scrollHeight - window.innerHeight
      if (!this.gliding) this.goal = window.scrollY
      this.goal = Math.max(0, Math.min(limit, this.goal + step))
      if (!this.gliding) { this.gliding = true; this.glide() }
    }
    window.addEventListener("wheel", this.onWheel, { passive: false })
  }

  glide() {
    const from = window.scrollY
    const left = this.goal - from
    if (Math.abs(left) < 0.6) {
      window.scrollTo(0, this.goal)
      this.gliding = false
      return
    }
    window.scrollTo({ top: from + left * GLIDE, behavior: "instant" })
    this.glideFrame = requestAnimationFrame(() => this.glide())
  }

  // A box on the page that scrolls by itself keeps its own wheel.
  insideScroller(node) {
    for (let el = node; el && el !== document.body; el = el.parentElement) {
      if (!(el instanceof Element)) continue
      const overflow = getComputedStyle(el).overflowY
      if ((overflow === "auto" || overflow === "scroll") && el.scrollHeight > el.clientHeight + 1) return true
    }
    return false
  }
}
