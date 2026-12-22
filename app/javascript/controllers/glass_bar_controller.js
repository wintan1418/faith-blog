import { Controller } from "@hotwired/stimulus"

// The phone bottom bar's liquid glass (liquid_glass.css):
// - a lens slides to the open tab, stretching on the way and squashing as it
//   lands, and slides on from where it was on the last page;
// - drag along the bar and the lens follows the finger, swelling the icons it
//   passes; let go and it opens the nearest tab;
// - scrolling down slims the bar to icons, scrolling up brings it back.

// Kept between Turbo page loads, so the lens slides from the last tab.
let lastLens = null

export default class extends Controller {
  static targets = ["bar", "lens", "tab"]

  connect() {
    this.calm = window.matchMedia("(prefers-reduced-motion: reduce)").matches
    this.dragging = false
    this.moved = false
    this.suppressClick = false
    this.lastY = window.scrollY

    this.onScroll = this.onScroll.bind(this)
    this.onClickCapture = this.onClickCapture.bind(this)
    window.addEventListener("scroll", this.onScroll, { passive: true })
    this.barTarget.addEventListener("click", this.onClickCapture, true)

    // The bar changes width when it slims; keep the lens on its tab.
    this.resize = new ResizeObserver(() => { if (!this.dragging) this.place(this.activeTab(), false) })
    this.resize.observe(this.barTarget)

    this.arrive()
  }

  disconnect() {
    window.removeEventListener("scroll", this.onScroll)
    this.barTarget.removeEventListener("click", this.onClickCapture, true)
    this.resize?.disconnect()
  }

  // ── Lens ──────────────────────────────────────────────────────────────
  activeTab() {
    return this.tabTargets.find(tab => tab.classList.contains("is-active")) || null
  }

  arrive() {
    const tab = this.activeTab()
    if (!tab) return
    if (lastLens && !this.calm) {
      this.setLens(lastLens.left, lastLens.width, true)
      requestAnimationFrame(() => requestAnimationFrame(() => this.place(tab, true)))
    } else {
      this.place(tab, false, true)
    }
  }

  place(tab, stretch, instant = false) {
    const lens = this.lensTarget
    if (!tab) {
      lens.classList.remove("is-placed")
      return
    }
    const left = tab.offsetLeft
    const width = tab.offsetWidth
    if (stretch && !this.calm) this.wobble(parseFloat(lens.style.left) || left, left)
    this.setLens(left, width, instant)
    lastLens = { left, width }
  }

  setLens(left, width, instant) {
    const lens = this.lensTarget
    lens.classList.toggle("is-instant", instant)
    lens.style.left = `${left}px`
    lens.style.width = `${width}px`
    lens.classList.add("is-placed")
    if (instant) requestAnimationFrame(() => lens.classList.remove("is-instant"))
  }

  // Stretch toward where it's going, then squash as it lands.
  wobble(from, to) {
    const pull = Math.min(0.5, Math.abs(to - from) / 320)
    if (pull < 0.03 || !this.lensTarget.animate) return
    this.lensTarget.animate([
      { transform: "scale(1, 1)" },
      { transform: `scale(${1 + pull}, ${1 - pull * 0.35})`, offset: 0.35 },
      { transform: `scale(${1 - pull * 0.18}, ${1 + pull * 0.12})`, offset: 0.75 },
      { transform: "scale(1, 1)" }
    ], { duration: 560, easing: "ease-out" })
  }

  // ── Touch ─────────────────────────────────────────────────────────────
  press(event) {
    this.barTarget.classList.add("is-pressed", "is-lit")
    this.light(event)
    if (event.target.closest(".fc-bottom-nav-compose")) return
    this.dragging = true
    this.moved = false
    this.startX = event.clientX
    this.lastX = event.clientX
    this.lastT = event.timeStamp
  }

  move(event) {
    this.light(event)
    if (!this.dragging) return
    if (!this.moved && Math.abs(event.clientX - this.startX) < 8) return
    if (!this.moved) {
      this.moved = true
      this.lensTarget.classList.add("is-dragging")
    }
    this.follow(event)
  }

  release(event) {
    this.barTarget.classList.remove("is-pressed")
    if (event.pointerType !== "mouse") this.barTarget.classList.remove("is-lit")
    if (!this.dragging) return
    this.dragging = false
    if (!this.moved) return

    this.lensTarget.classList.remove("is-dragging")
    this.lensTarget.style.transform = ""
    this.tabTargets.forEach(tab => tab.style.removeProperty("--lg-mag"))

    // A drag opens the tab it ends on, not the one it started on.
    const tab = this.nearest(event.clientX)
    this.place(tab, true)
    this.suppressClick = true
    setTimeout(() => {
      this.suppressClick = false
      if (tab && !tab.classList.contains("is-active")) tab.click()
    }, 0)
  }

  leave(event) {
    if (!this.dragging) this.barTarget.classList.remove("is-lit")
    if (this.dragging && event.pointerType === "mouse") this.release(event)
  }

  onClickCapture(event) {
    if (this.suppressClick) {
      event.preventDefault()
      event.stopPropagation()
      return
    }
    // A plain tap: slide the lens there right away, before the page loads.
    const tab = this.tabTargets.find(t => t.contains(event.target))
    if (tab) this.place(tab, true)
  }

  follow(event) {
    const bar = this.barTarget.getBoundingClientRect()
    const width = this.lensTarget.offsetWidth || 60
    const x = Math.min(bar.width - width - 6, Math.max(6, event.clientX - bar.left - width / 2))
    this.lensTarget.style.left = `${x}px`
    if (this.calm) return

    const speed = Math.min(1, Math.abs(event.clientX - this.lastX) / Math.max(8, event.timeStamp - this.lastT))
    this.lastX = event.clientX
    this.lastT = event.timeStamp
    this.lensTarget.style.transform = `scale(${1.18 + speed * 0.3}, ${1.12 - speed * 0.12})`

    const middle = bar.left + x + width / 2
    this.tabTargets.forEach(tab => {
      const box = tab.getBoundingClientRect()
      const distance = Math.abs(box.left + box.width / 2 - middle)
      tab.style.setProperty("--lg-mag", (1 + 0.3 * Math.max(0, 1 - distance / 70)).toFixed(3))
    })
  }

  nearest(clientX) {
    let best = null
    let bestDistance = Infinity
    this.tabTargets.forEach(tab => {
      const box = tab.getBoundingClientRect()
      const distance = Math.abs(box.left + box.width / 2 - clientX)
      if (distance < bestDistance) { best = tab; bestDistance = distance }
    })
    return best
  }

  light(event) {
    const bar = this.barTarget.getBoundingClientRect()
    this.barTarget.style.setProperty("--lg-x", `${event.clientX - bar.left}px`)
    this.barTarget.style.setProperty("--lg-y", `${event.clientY - bar.top}px`)
  }

  // ── Scroll ────────────────────────────────────────────────────────────
  onScroll() {
    const y = window.scrollY
    const delta = y - this.lastY
    if (Math.abs(delta) < 6) return
    this.element.classList.toggle("is-compact", delta > 0 && y > 120)
    this.lastY = y
  }
}
