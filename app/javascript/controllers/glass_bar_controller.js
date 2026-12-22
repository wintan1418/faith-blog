import { Controller } from "@hotwired/stimulus"

// The phone bottom bar's liquid glass (liquid_glass.css).
//
// The lens is a drop of liquid, not a sliding box: its two edges are separate
// springs. Moving to a tab, the leading edge shoots ahead and the trailing
// edge catches up, so the drop stretches between tabs and wobbles as it lands.
// Its height gives a little as it stretches (and swells as it squeezes back),
// so it always stays a rounded drop and never a squashed oval.
//
// The drop's position and speed live outside the controller, so when Turbo
// swaps in the next page mid-move it carries on from exactly where it was.
// Drag along the bar and the drop follows the finger; let go and it opens the
// nearest tab. Scrolling down slims the bar to icons; scrolling up restores it.

const LEAD = { stiffness: 620, damping: 24 }   // the edge in front: quick, a touch springy
const TRAIL = { stiffness: 300, damping: 22 }  // the edge behind: slower, so the drop stretches
const HOLD = { stiffness: 900, damping: 40 }   // following a finger
const DROP_MAX = 54                            // resting drop: a round bead around the icon

// Shared across page loads: where the drop is and how fast it's going.
const drop = { left: null, right: null, vLeft: 0, vRight: 0 }

// The incoming page's drop is drawn where this one is before the page shows,
// so the swap never flashes an empty bar.
let lastStyle = null
document.addEventListener("turbo:before-render", event => {
  const lens = event.detail.newBody?.querySelector(".lg-lens")
  if (!lens || !lastStyle) return
  lens.style.cssText = lastStyle
  lens.classList.add("is-placed")
})

export default class extends Controller {
  static targets = ["bar", "lens", "tab", "map"]

  connect() {
    this.calm = window.matchMedia("(prefers-reduced-motion: reduce)").matches
    this.dragging = false
    this.moved = false
    this.suppressClick = false
    this.lastY = window.scrollY
    this.frame = null

    this.onScroll = this.onScroll.bind(this)
    this.onClickCapture = this.onClickCapture.bind(this)
    this.tick = this.tick.bind(this)
    window.addEventListener("scroll", this.onScroll, { passive: true })
    this.barTarget.addEventListener("click", this.onClickCapture, true)

    // The bar changes size when it collapses: keep the drop on its tab and
    // redraw the refraction map to the new size.
    this.refract = this.canRefract()
    document.documentElement.classList.toggle("lg-refract", this.refract)
    this.resize = new ResizeObserver(() => {
      if (!this.dragging) this.aim(this.activeTab(), { instant: !this.running })
      this.drawMap()
    })
    this.resize.observe(this.barTarget)

    this.arrive()
  }

  disconnect() {
    cancelAnimationFrame(this.frame)
    window.removeEventListener("scroll", this.onScroll)
    this.barTarget.removeEventListener("click", this.onClickCapture, true)
    this.resize?.disconnect()
  }

  // ── The drop ──────────────────────────────────────────────────────────
  activeTab() {
    return this.tabTargets.find(tab => tab.classList.contains("is-active")) || null
  }

  arrive() {
    const tab = this.activeTab()
    if (!tab) {
      this.lensTarget.classList.remove("is-placed")
      return
    }
    this.lensTarget.classList.add("is-placed")
    const fresh = drop.left === null || this.calm
    this.aim(tab, { instant: fresh })
  }

  // Where the drop should rest on a tab: centred, no wider than DROP_MAX.
  restFor(tab) {
    const width = Math.min(tab.offsetWidth - 4, DROP_MAX)
    const left = tab.offsetLeft + (tab.offsetWidth - width) / 2
    return { left, right: left + width }
  }

  aim(tab, { instant = false } = {}) {
    if (!tab) return
    this.target = this.restFor(tab)
    this.restWidth = this.target.right - this.target.left
    this.landingTab = tab
    if (instant) {
      Object.assign(drop, { left: this.target.left, right: this.target.right, vLeft: 0, vRight: 0 })
      this.draw()
      return
    }
    this.start()
  }

  start() {
    if (this.running) return
    this.running = true
    this.lastT = performance.now()
    this.frame = requestAnimationFrame(this.tick)
  }

  tick(now) {
    const dt = Math.min(0.032, (now - this.lastT) / 1000)
    this.lastT = now
    const { left, right } = this.target
    const goingRight = (left + right) / 2 > (drop.left + drop.right) / 2
    const leftSpring = this.dragging ? HOLD : (goingRight ? TRAIL : LEAD)
    const rightSpring = this.dragging ? HOLD : (goingRight ? LEAD : TRAIL)

    drop.vLeft += (leftSpring.stiffness * (left - drop.left) - leftSpring.damping * drop.vLeft) * dt
    drop.vRight += (rightSpring.stiffness * (right - drop.right) - rightSpring.damping * drop.vRight) * dt
    drop.left += drop.vLeft * dt
    drop.right += drop.vRight * dt
    // A drop can't turn itself inside out.
    if (drop.right - drop.left < this.restWidth * 0.6) {
      const middle = (drop.left + drop.right) / 2
      drop.left = middle - this.restWidth * 0.3
      drop.right = middle + this.restWidth * 0.3
    }
    this.draw()

    const settled = Math.abs(drop.vLeft) + Math.abs(drop.vRight) < 6 &&
      Math.abs(drop.left - left) + Math.abs(drop.right - right) < 0.6
    if (settled && !this.dragging) {
      Object.assign(drop, { left, right, vLeft: 0, vRight: 0 })
      this.draw()
      this.running = false
      this.pop(this.landingTab)
      return
    }
    this.frame = requestAnimationFrame(this.tick)
  }

  // Width from the edges; height trades off against width like a real drop.
  draw() {
    const lens = this.lensTarget
    const barHeight = this.barTarget.clientHeight
    const fullHeight = barHeight - 10
    // Drawn inside the capsule even when the drop overshoots its edge.
    const left = Math.max(4, drop.left)
    const width = Math.min(this.barTarget.clientWidth - 4, drop.right) - left
    const rest = this.restWidth || width
    const give = Math.min(1.12, Math.max(0.78, Math.pow(rest / width, 0.45)))
    const height = fullHeight * give
    lens.style.width = `${width}px`
    lens.style.height = `${height}px`
    lens.style.transform = `translate3d(${left}px, ${(barHeight - height) / 2}px, 0)`
    lastStyle = lens.style.cssText
  }

  // The icon plays its own small moment as the drop lands under it
  // (liquid_glass.css, "Icon moments").
  pop(tab) {
    if (!tab || this.calm || this.popped === tab) return
    this.popped = tab
    tab.classList.remove("lg-play")
    void tab.offsetWidth
    tab.classList.add("lg-play")
    clearTimeout(this.popTimer)
    this.popTimer = setTimeout(() => tab.classList.remove("lg-play"), 1200)
  }

  // ── Refraction ──────────────────────────────────────────────────────
  // Backdrop SVG filters only work in Chromium (Chrome, Edge, Android's web
  // views). Safari and Firefox keep the plain frosted glass.
  canRefract() {
    if (this.calm || !this.hasMapTarget) return false
    if (window.matchMedia("(prefers-reduced-transparency: reduce)").matches) return false
    // Chrome on iPhone is Safari underneath (its agent says CriOS, not Chrome/).
    return /Chrome\//.test(navigator.userAgent) && !/iPhone|iPad/.test(navigator.userAgent)
  }

  // A displacement map for the capsule: flat in the middle, and within a
  // bezel along the rounded edge it pulls the page inward, more strongly the
  // nearer the edge (red = sideways, green = up and down, 128 = no shift).
  drawMap() {
    if (!this.refract) return
    const width = Math.round(this.barTarget.clientWidth)
    const height = Math.round(this.barTarget.clientHeight)
    if (!width || !height || (width === this.mapW && height === this.mapH)) return
    this.mapW = width
    this.mapH = height

    const canvas = document.createElement("canvas")
    canvas.width = width
    canvas.height = height
    const context = canvas.getContext("2d")
    const image = context.createImageData(width, height)
    const radius = height / 2
    const bezel = Math.min(16, radius)
    for (let y = 0; y < height; y++) {
      for (let x = 0; x < width; x++) {
        // Nearest point on the capsule's spine, then the way out to the edge.
        const spineX = Math.min(width - radius, Math.max(radius, x + 0.5))
        const dx = x + 0.5 - spineX
        const dy = y + 0.5 - radius
        const length = Math.hypot(dx, dy) || 1
        const fromEdge = radius - length
        let push = 0
        if (fromEdge < bezel) push = Math.pow(1 - Math.max(0, fromEdge) / bezel, 2)
        const i = (y * width + x) * 4
        image.data[i] = 128 - Math.round((dx / length) * push * 127)
        image.data[i + 1] = 128 - Math.round((dy / length) * push * 127)
        image.data[i + 2] = 128
        image.data[i + 3] = 255
      }
    }
    context.putImageData(image, 0, 0)
    this.mapTarget.setAttribute("width", width)
    this.mapTarget.setAttribute("height", height)
    this.mapTarget.setAttribute("href", canvas.toDataURL())
  }

  // ── Touch ─────────────────────────────────────────────────────────────
  press(event) {
    this.barTarget.classList.add("is-pressed", "is-lit")
    this.light(event)
    if (event.target.closest(".fc-bottom-nav-compose")) return
    this.dragging = true
    this.moved = false
    this.startX = event.clientX
    if (!this.calm && this.activeTab()?.contains(event.target)) this.swell(true)
  }

  // Pressed, the drop swells and turns to clear glass, like iOS's controls.
  swell(on) {
    this.lensTarget.classList.toggle("is-held", on)
    if (!this.target) return
    const grow = on ? 4 : -4
    this.target = { left: this.target.left - grow, right: this.target.right + grow }
    this.start()
  }

  move(event) {
    this.light(event)
    if (!this.dragging) return
    if (!this.moved && Math.abs(event.clientX - this.startX) < 8) return
    if (!this.moved) {
      this.moved = true
      this.lensTarget.classList.add("is-held")
    }
    this.follow(event)
  }

  release(event) {
    this.barTarget.classList.remove("is-pressed")
    if (event.pointerType !== "mouse") this.barTarget.classList.remove("is-lit")
    if (!this.dragging) return
    this.dragging = false
    if (!this.moved) {
      if (this.lensTarget.classList.contains("is-held")) this.aim(this.activeTab())
      this.lensTarget.classList.remove("is-held")
      return
    }

    this.lensTarget.classList.remove("is-held")
    this.tabTargets.forEach(tab => tab.style.removeProperty("--lg-mag"))

    // A drag opens the tab it ends on, not the one it started on.
    const tab = this.nearest(event.clientX)
    this.popped = null
    this.aim(tab)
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
    const tab = this.tabTargets.find(t => t.contains(event.target))
    // Collapsed: tapping the open tab opens the bar back up.
    if (tab && this.element.classList.contains("is-compact") && tab.classList.contains("is-active")) {
      event.preventDefault()
      event.stopPropagation()
      this.element.classList.remove("is-compact")
      return
    }
    // A plain tap: the drop sets off right away; the next page picks it up mid-move.
    if (tab && !this.calm) {
      this.popped = null
      this.aim(tab)
    }
  }

  // While held, the drop swells a little and follows the finger.
  follow(event) {
    const bar = this.barTarget.getBoundingClientRect()
    const width = (this.restWidth || 60) * 1.18
    const middle = Math.min(bar.width - width / 2 - 4, Math.max(width / 2 + 4, event.clientX - bar.left))
    this.target = { left: middle - width / 2, right: middle + width / 2 }
    if (this.calm) {
      Object.assign(drop, this.target)
      this.draw()
    } else {
      this.start()
    }

    this.tabTargets.forEach(tab => {
      const distance = Math.abs(tab.offsetLeft + tab.offsetWidth / 2 - middle)
      tab.style.setProperty("--lg-mag", (1 + 0.25 * Math.max(0, 1 - distance / 70)).toFixed(3))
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
