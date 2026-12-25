import { Controller } from "@hotwired/stimulus"

// The phone bottom bar's liquid glass (liquid_glass.css).
//
// The lens is a drop of liquid, not a sliding box: its two edges are separate
// springs. Moving to a tab, the leading edge shoots ahead and the trailing
// edge catches up, so the drop stretches between tabs and wobbles as it lands.
// Its height gives a little as it stretches (and swells as it squeezes back),
// so it always stays a rounded drop and never a squashed oval.
//
// Held, dragged or travelling, the drop lifts: it grows taller than the bar
// and magnifies the icons under it (a 1.4x copy of the icon row inside the
// lens), with a thin rainbow rim, then settles back to a flat pill.
//
// The drop's position and speed live outside the controller, so when Turbo
// swaps in the next page mid-move it carries on from exactly where it was.
// Drag along the bar and the drop follows the finger; let go and it opens the
// nearest tab. Scrolling down splits the bar into the open tab (a circle on
// the left) and Breathe (on the right); scrolling up brings it all back.
//
// Calm is the default: the drop glides straight to the open tab, never
// lifts, wobbles or stretches, and the bar stays whole while you scroll.
// The springy drop and the bar that splits on scroll come back only for
// members who switch on Lively motion (html.motion-lively, Settings,
// Appearance), and never under the phone's Reduce Motion.
//
// Above the bar, a row grows out of it for what's happening now. Anything can
// fill it with a "glass-bar:accessory" event on document:
//   detail: { kind, priority, title, sub, lead (node), href, onTap, dismissKey }
//   detail: { kind, clear: true }
// The highest priority shows. Built in: a breath posting (posting), the
// feed's new breaths (new_posts_pill_controller), a Live Moment happening now
// (data-glass-bar-live-value), and an unfinished breath (draft_keeper's copy).

const LEAD = { stiffness: 620, damping: 24 }   // the edge in front: quick, a touch springy
const TRAIL = { stiffness: 300, damping: 22 }  // the edge behind: slower, so the drop stretches
const HOLD = { stiffness: 900, damping: 40 }   // following a finger
const LIFT = { stiffness: 420, damping: 26 }   // lifting above the bar and settling back
const DROP_MAX = 54                            // resting drop: a round bead around the icon
const LIFT_HEIGHT = 70                         // lifted: taller than the 58px bar
const LIFT_WIDEN = 9                           // and a little wider each side
const MAGNIFY = 1.4

const DRAFT_KEY = "brethreign:draft:new-breath"
const DRAFT_MAX_AGE = 2 * 24 * 60 * 60 * 1000
const PRIORITY = { posting: 40, "new-posts": 30, live: 20, draft: 10 }

// Shared across page loads: where the drop is and how fast it's going.
const drop = { left: null, right: null, vLeft: 0, vRight: 0, lift: 0, vLift: 0 }

// Shared across page loads: what the row above the bar could show.
const slots = new Map()
const posting = { state: null, at: 0 }
const bars = new Set()

document.addEventListener("glass-bar:accessory", event => {
  const detail = event.detail || {}
  if (!detail.kind) return
  if (detail.clear) slots.delete(detail.kind)
  else slots.set(detail.kind, { priority: PRIORITY[detail.kind] ?? 0, ...detail })
  bars.forEach(bar => bar.renderAccessory())
})

// The incoming page's drop is drawn where this one is before the page shows,
// so the swap never flashes an empty bar.
let lastStyle = null
document.addEventListener("turbo:before-render", event => {
  const lens = event.detail.newBody?.querySelector(".lg-lens")
  if (!lens || !lastStyle) return
  lens.style.cssText = lastStyle
  lens.classList.add("is-placed")
})

// A new breath leaving the composer: the Breathe button and the row show it.
const isNewBreath = form => form?.matches?.(".fc-composer-form") && !form.querySelector("input[name='_method']")
document.addEventListener("turbo:submit-start", event => {
  const form = event.target
  const submitter = event.detail?.formSubmission?.submitter
  if (!isNewBreath(form) || submitter?.value === "draft") return
  setPosting("sending")
})
document.addEventListener("turbo:submit-end", event => {
  if (!isNewBreath(event.target) || posting.state !== "sending") return
  if (event.detail?.success) {
    setPosting("done")
    setTimeout(() => { if (posting.state === "done") setPosting(null) }, 2200)
  } else {
    setPosting(null)
  }
})
function setPosting(state) {
  posting.state = state
  posting.at = Date.now()
  if (state === "done") slots.delete("draft")
  if (state) {
    slots.set("posting", { kind: "posting", priority: PRIORITY.posting,
      title: state === "sending" ? "Posting your breath…" : "Breath posted" })
  } else {
    slots.delete("posting")
  }
  bars.forEach(bar => bar.renderAccessory())
}

const forgotten = key => { try { return localStorage.getItem(`lg-acc-hide:${key}`) === "1" } catch (_) { return false } }
const forget = key => { try { localStorage.setItem(`lg-acc-hide:${key}`, "1") } catch (_) { /* nothing to keep */ } }

export default class extends Controller {
  static targets = ["bar", "lens", "tab", "map", "mag", "home", "breathe", "acc"]
  static values = { live: Object }

  connect() {
    this.still = window.matchMedia("(prefers-reduced-motion: reduce)").matches
    this.calm = this.still || !document.documentElement.classList.contains("motion-lively")
    this.dragging = false
    this.moved = false
    this.held = false
    this.travelling = false
    this.suppressClick = false
    // Read in onResize, once laid out: scrollY here would force a layout.
    this.lastY = 0
    this.frame = null

    this.onScroll = this.onScroll.bind(this)
    this.onClickCapture = this.onClickCapture.bind(this)
    this.tick = this.tick.bind(this)
    window.addEventListener("scroll", this.onScroll, { passive: true })
    this.barTarget.addEventListener("click", this.onClickCapture, true)

    this.refract = this.canRefract()
    document.documentElement.classList.toggle("lg-refract", this.refract)
    // Nothing here reads the layout: right after a page swap that would make
    // the browser lay out the whole new page early, in the middle of the
    // swap. The observer runs once the page has been laid out (and again on
    // every resize), so the bar measures itself there, in one go, and only
    // then places the drop.
    this.box = null
    this.resize = new ResizeObserver(() => this.onResize())
    this.resize.observe(this.barTarget)

    this.fillHome()

    bars.add(this)
    this.watchLive()
    this.watchDraft()
    this.renderAccessory()
  }

  disconnect() {
    cancelAnimationFrame(this.frame)
    clearTimeout(this.glideTimer)
    window.removeEventListener("scroll", this.onScroll)
    this.barTarget.removeEventListener("click", this.onClickCapture, true)
    this.resize?.disconnect()
    bars.delete(this)
    document.removeEventListener("visibilitychange", this.onVisible)
  }

  // Reads every size the bar needs at once (layout is already done when the
  // observer runs, so these are free), before anything is written.
  measure() {
    const bar = this.barTarget
    const tabs = new Map(this.tabTargets.map(tab => [tab, {
      left: tab.offsetLeft, top: tab.offsetTop, width: tab.offsetWidth, height: tab.offsetHeight
    }]))
    return { width: bar.clientWidth, height: bar.clientHeight, tabs }
  }

  onResize() {
    const first = !this.box
    const old = this.box
    this.box = this.measure()
    if (first) {
      this.lastY = window.scrollY
      this.arrive()
    } else {
      const same = old.width === this.box.width && old.height === this.box.height
      if (same) return
      if (!this.dragging) this.aim(this.activeTab(), { instant: !this.running })
    }
    // The magnified copy only shows while the drop is lifted (Lively).
    if (!this.calm) this.buildMagnifier()
    this.drawMap()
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
    if (fresh) Object.assign(drop, { lift: 0, vLift: 0 })
    // Arriving mid-move from the last page: keep lifted until it lands.
    if (!fresh && drop.lift > 0.05) this.travelling = true
    // Calm: the new page drew the drop where the last one left it; glide it
    // across to this page's tab instead of springing.
    if (this.calm && !this.still && drop.left !== null) {
      requestAnimationFrame(() => this.glide(tab))
      return
    }
    this.aim(tab, { instant: fresh })
  }

  // Where the drop should rest on a tab: centred, no wider than DROP_MAX.
  restFor(tab) {
    const box = this.box?.tabs.get(tab) || { left: tab.offsetLeft, width: tab.offsetWidth }
    const width = Math.min(box.width - 4, DROP_MAX)
    const left = box.left + (box.width - width) / 2
    return { left, right: left + width }
  }

  aim(tab, { instant = false } = {}) {
    if (!tab) return
    this.target = this.restFor(tab)
    this.restWidth = this.target.right - this.target.left
    this.landingTab = tab
    // Calm: no springs once the finger is off; a short, even glide (CSS).
    if (this.calm && !this.dragging && !instant) {
      this.glide(tab)
      return
    }
    if (instant) {
      Object.assign(drop, { left: this.target.left, right: this.target.right, vLeft: 0, vRight: 0 })
      this.draw()
      return
    }
    this.start()
  }

  glide(tab) {
    if (!tab) return
    this.target = this.restFor(tab)
    this.restWidth = this.target.right - this.target.left
    this.landingTab = tab
    cancelAnimationFrame(this.frame)
    this.running = false
    if (!this.still) this.lensTarget.classList.add("is-gliding")
    Object.assign(drop, { left: this.target.left, right: this.target.right, vLeft: 0, vRight: 0, lift: 0, vLift: 0 })
    this.draw()
    clearTimeout(this.glideTimer)
    this.glideTimer = setTimeout(() => this.lensTarget.classList.remove("is-gliding"), 260)
  }

  lifted() {
    return !this.calm && (this.held || (this.dragging && this.moved) || this.travelling)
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

    const landed = Math.abs(drop.vLeft) + Math.abs(drop.vRight) < 6 &&
      Math.abs(drop.left - left) + Math.abs(drop.right - right) < 0.6
    // Travelling to a tab: it settles back into the bar once it has landed.
    if (landed && this.travelling && !this.dragging) this.travelling = false

    const liftTo = this.lifted() ? 1 : 0
    drop.vLift += (LIFT.stiffness * (liftTo - drop.lift) - LIFT.damping * drop.vLift) * dt
    drop.lift += drop.vLift * dt
    this.draw()

    const liftDone = Math.abs(drop.lift - liftTo) < 0.01 && Math.abs(drop.vLift) < 0.05
    if (landed && liftDone && !this.dragging && !this.held) {
      Object.assign(drop, { left, right, vLeft: 0, vRight: 0, lift: liftTo, vLift: 0 })
      this.draw()
      this.running = false
      this.pop(this.landingTab)
      return
    }
    this.frame = requestAnimationFrame(this.tick)
  }

  // Width from the edges; height trades off against width like a real drop.
  // Lifted, it rises past the bar and shows the magnified icons.
  draw() {
    const lens = this.lensTarget
    const barHeight = this.box?.height ?? this.barTarget.clientHeight
    const barWidth = this.box?.width ?? this.barTarget.clientWidth
    const fullHeight = barHeight - 10
    const lift = Math.max(0, Math.min(1.2, drop.lift || 0))
    const widen = LIFT_WIDEN * lift
    // Drawn inside the capsule even when the drop overshoots its edge.
    const left = Math.max(4, drop.left) - widen
    const width = Math.min(barWidth - 4, drop.right) + widen - left
    const rest = this.restWidth || width
    const give = Math.min(1.12, Math.max(0.78, Math.pow(rest / Math.max(1, width - 2 * widen), 0.45)))
    const speed = Math.abs(drop.vLeft) + Math.abs(drop.vRight)
    const liftedHeight = LIFT_HEIGHT - Math.min(10, speed / 180)
    const height = fullHeight * give + (liftedHeight - fullHeight * give) * lift
    const top = (barHeight - height) / 2
    lens.style.width = `${width}px`
    lens.style.height = `${height}px`
    lens.style.transform = `translate3d(${left}px, ${top}px, 0)`
    lens.style.setProperty("--lg-lift", lift.toFixed(3))
    lens.classList.toggle("is-up", lift > 0.02)

    // The magnified copy: scaled about the lens's centre, so the icon under
    // the middle of the lens lines up with the real one.
    if (lift > 0.02 && this.hasMagTarget) {
      const cx = left + width / 2
      const cy = barHeight / 2
      this.magTarget.style.transform =
        `translate3d(${-left + cx - MAGNIFY * cx}px, ${-top + cy - MAGNIFY * cy}px, 0) scale(${MAGNIFY})`
    }
    lastStyle = lens.style.cssText
  }

  // The copy of the icon row the lens magnifies: each icon at its tab's place.
  buildMagnifier() {
    if (!this.hasMagTarget) return
    const box = this.box || this.measure()
    this.magTarget.style.width = `${box.width}px`
    this.magTarget.style.height = `${box.height}px`
    this.magTarget.replaceChildren(...this.tabTargets.map(tab => {
      const icon = tab.querySelector("svg")
      const place = box.tabs.get(tab)
      const holder = document.createElement("span")
      holder.className = `lg-mag-tab${tab.classList.contains("is-active") ? " is-active" : ""}`
      holder.style.left = `${place.left}px`
      holder.style.top = `${place.top}px`
      holder.style.width = `${place.width}px`
      holder.style.height = `${place.height}px`
      if (icon) {
        const copy = icon.cloneNode(true)
        copy.removeAttribute("id")
        holder.append(copy)
      }
      return holder
    }))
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
    // Lively only: the edge refraction bends the content passing under the
    // bar, which reads as shimmer while scrolling.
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
    const width = Math.round(this.box?.width ?? this.barTarget.clientWidth)
    const height = Math.round(this.box?.height ?? this.barTarget.clientHeight)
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
    this.dragging = true
    this.moved = false
    this.startX = event.clientX
    if (!this.calm && this.activeTab()?.contains(event.target)) this.swell(true)
  }

  // Pressed, the drop lifts and turns to clear glass, like iOS's controls.
  swell(on) {
    this.held = on
    if (!this.target) return
    this.start()
  }

  move(event) {
    this.light(event)
    if (!this.dragging) return
    if (!this.moved && Math.abs(event.clientX - this.startX) < 8) return
    this.moved = true
    this.follow(event)
  }

  release(event) {
    this.barTarget.classList.remove("is-pressed")
    if (event.pointerType !== "mouse") this.barTarget.classList.remove("is-lit")
    if (!this.dragging) return
    this.dragging = false
    if (!this.moved) {
      if (this.held) {
        this.held = false
        this.aim(this.activeTab())
      }
      return
    }

    this.held = false
    // A drag opens the tab it ends on, not the one it started on. It stays
    // lifted while it slides there.
    const tab = this.nearest(event.clientX)
    this.popped = null
    this.travelling = !tab?.classList.contains("is-active")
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
    // A plain tap: the drop lifts and sets off right away; the next page
    // picks it up mid-move and sets it down.
    const tab = this.tabTargets.find(t => t.contains(event.target))
    if (tab && !this.calm && !tab.classList.contains("is-active")) {
      this.popped = null
      this.travelling = true
      this.aim(tab)
    } else if (tab && this.calm && !tab.classList.contains("is-active")) {
      // Calm: glide to the tapped tab at once, so the tap answers while the
      // next page loads.
      this.glide(tab)
    }
  }

  // While held, the drop follows the finger.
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

  // ── Collapse ──────────────────────────────────────────────────────────
  // The circle on the left shows the open tab (or Feed on other pages).
  fillHome() {
    if (!this.hasHomeTarget) return
    const tab = this.activeTab() || this.tabTargets[0]
    const icon = tab?.querySelector("svg")
    if (!icon) return
    const copy = icon.cloneNode(true)
    copy.classList.add("lg-home-ico")
    this.homeTarget.classList.toggle("is-active", !!this.activeTab())
    this.homeTarget.replaceChildren(copy)
  }

  onScroll() {
    // Calm: the bar stays whole and in place while you scroll.
    if (this.calm) return
    const y = window.scrollY
    const delta = y - this.lastY
    if (Math.abs(delta) < 6) return
    this.setCompact(delta > 0 && y > 120)
    this.lastY = y
  }

  setCompact(on) {
    if (this.element.classList.contains("is-compact") === on) return
    this.element.classList.toggle("is-compact", on)
    if (this.hasHomeTarget) {
      this.homeTarget.setAttribute("aria-hidden", on ? "false" : "true")
      this.homeTarget.tabIndex = on ? 0 : -1
    }
  }

  expand() {
    this.setCompact(false)
  }

  // ── The row above the bar ─────────────────────────────────────────────
  watchLive() {
    const live = this.liveValue
    if (!live?.title || !live?.url) return
    const key = `live:${live.slug}`
    if (forgotten(key)) return
    slots.set("live", { kind: "live", priority: PRIORITY.live, title: live.title, sub: live.sub || "Live now",
      href: live.url, dismissKey: key, lead: "pulse" })
  }

  watchDraft() {
    const check = () => {
      let saved = null
      try { saved = JSON.parse(localStorage.getItem(DRAFT_KEY) || "null") } catch (_) { saved = null }
      const text = saved ? textOf(saved.html) || saved.title || "" : ""
      const fresh = saved && Date.now() - (saved.at || 0) < DRAFT_MAX_AGE
      const key = `draft:${saved?.at}`
      if (fresh && text && !forgotten(key)) {
        slots.set("draft", { kind: "draft", priority: PRIORITY.draft, title: "Finish your breath",
          sub: text.length > 60 ? `${text.slice(0, 60)}…` : text, dismissKey: key, lead: "pencil",
          onTap: () => this.hasBreatheTarget && this.breatheTarget.click() })
      } else {
        slots.delete("draft")
      }
    }
    check()
    this.onVisible = () => { if (document.visibilityState === "visible") { check(); this.renderAccessory() } }
    document.addEventListener("visibilitychange", this.onVisible)
  }

  renderAccessory() {
    if (this.hasBreatheTarget) {
      this.breatheTarget.classList.toggle("is-sending", posting.state === "sending")
      this.breatheTarget.classList.toggle("is-done", posting.state === "done")
    }
    const slot = [...slots.values()].sort((a, b) => b.priority - a.priority)[0]
    tellNative(slot)
    if (!this.hasAccTarget) return
    const acc = this.accTarget
    const shownKey = slot ? `${slot.kind}|${slot.title}|${slot.sub || ""}` : null
    if (shownKey === this.shownKey) return
    this.shownKey = shownKey

    if (!slot) {
      acc.classList.add("is-gone")
      return
    }
    const fill = () => {
      acc.replaceChildren(...this.accessoryParts(slot))
      acc.dataset.kind = slot.kind
      acc.classList.remove("is-gone")
      if (slot.kind === "posting" && posting.state === "sending") {
        requestAnimationFrame(() => acc.classList.add("is-going"))
      } else if (slot.kind === "posting") {
        acc.classList.add("is-going", "is-finished")
      }
    }
    // Swapping one thing for another: sink back into the bar, then rise again.
    if (!acc.classList.contains("is-gone") && acc.dataset.kind && acc.dataset.kind !== slot.kind) {
      acc.classList.add("is-gone")
      clearTimeout(this.swapTimer)
      this.swapTimer = setTimeout(fill, 220)
    } else {
      acc.classList.remove("is-going", "is-finished")
      fill()
    }
  }

  accessoryParts(slot) {
    const main = document.createElement(slot.href ? "a" : "button")
    main.className = "lg-acc-main"
    if (slot.href) main.href = slot.href
    else main.type = "button"
    if (slot.onTap) main.addEventListener("click", event => { event.preventDefault(); slot.onTap() })
    if (!slot.href && !slot.onTap) main.disabled = true

    const lead = document.createElement("span")
    lead.className = `lg-acc-lead is-${slot.lead || slot.kind}`
    lead.setAttribute("aria-hidden", "true")
    if (slot.leadNode) lead.append(slot.leadNode.cloneNode(true))
    const text = document.createElement("span")
    text.className = "lg-acc-text"
    const title = document.createElement("b")
    title.textContent = slot.title
    text.append(title)
    if (slot.sub) {
      const sub = document.createElement("small")
      sub.textContent = slot.sub
      text.append(sub)
    }
    main.append(lead, text)
    const parts = [main]

    if (slot.dismissKey) {
      const close = document.createElement("button")
      close.type = "button"
      close.className = "lg-acc-close"
      close.setAttribute("aria-label", "Hide")
      close.textContent = "✕"
      close.addEventListener("click", () => {
        forget(slot.dismissKey)
        slots.delete(slot.kind)
        bars.forEach(bar => bar.renderAccessory())
      })
      parts.push(close)
    }
    if (slot.kind === "posting") {
      const progress = document.createElement("span")
      progress.className = "lg-acc-progress"
      progress.append(document.createElement("i"))
      parts.push(progress)
    }
    return parts
  }
}

// Inside the apps this bar is hidden and the native bar shows the same row:
// the row's contents go to the app, and the app taps or hides it by clicking
// this page's own row (.lg-acc-main / .lg-acc-close), so both behave alike.
// While a dialog is open (the composer, a photo, the Bible), the row steps aside
// so it never covers the dialog's own buttons; a breath posting still shows.
const nativeBar = () => window.webkit?.messageHandlers?.brethreignBar || window.BrethreignBar
let toldNative = null
let lastSlot = null
let watchingDialogs = false

function tellNative(slot) {
  const bridge = nativeBar()
  if (!bridge) return
  lastSlot = slot
  document.documentElement.classList.add("has-native-row")
  if (!watchingDialogs) {
    watchingDialogs = true
    new MutationObserver(() => tellNative(lastSlot))
      .observe(document.documentElement, { subtree: true, attributes: true, attributeFilter: ["open"] })
  }
  const overlay = Boolean(document.querySelector("dialog[open]"))
  const message = slot
    ? { kind: slot.kind, title: slot.title || "", sub: slot.sub || "", tappable: Boolean(slot.href || slot.onTap),
        dismissable: Boolean(slot.dismissKey), posting: posting.state || "", overlay }
    : { kind: "", title: "", sub: "", tappable: false, dismissable: false, posting: posting.state || "", overlay }
  const json = JSON.stringify(message)
  if (json === toldNative) return
  toldNative = json
  try {
    if (window.webkit?.messageHandlers?.brethreignBar) window.webkit.messageHandlers.brethreignBar.postMessage(message)
    else window.BrethreignBar.post(json)
  } catch (_) {
    // An app without the row: nothing to tell.
  }
}

// Plain text of a saved draft's HTML, without putting it in the page.
function textOf(html) {
  if (!html) return ""
  const doc = new DOMParser().parseFromString(html, "text/html")
  return (doc.body.textContent || "").replace(/\s+/g, " ").trim()
}
