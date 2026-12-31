import { Controller } from "@hotwired/stimulus"

// Year One (/wrapped): the story player. Tap right for the next slide, left
// for the one before, hold or press pause to stop the clock. Each slide opens
// with a circle wipe from where the finger landed, then its own motion:
// staggered words (wrapped.css), counting numbers, and on some slides
// particles or confetti drawn on one shared canvas. The share card picture is
// drawn by share/year_card.js, loaded only when it is needed.
let cardModule
const loadCard = () => (cardModule ||= import("../share/year_card").catch((error) => { cardModule = null; throw error }))

const CONFETTI = ["#3ddc97", "#ffd166", "#ff5a5f", "#2e6bff", "#ffffff", "#ff8fb0"]
const PARTICLE = ["#ffffff", "#3ddc97", "#ffd166", "#bdebff"]
const calm = () => window.matchMedia?.("(prefers-reduced-motion: reduce)").matches

export default class extends Controller {
  static targets = [ "screen", "bars", "pause", "fx", "breath", "typed", "sky", "hearts", "dust", "status", "cardVerse", "cardRef" ]
  static values = { card: Object }

  connect() {
    this.slides = [...this.element.querySelectorAll(".yr-slide")]
    this.current = -1
    this.paused = false
    this.stagger()
    this.decorate()
    this.barsTarget.replaceChildren(...this.slides.map(() => {
      const bar = document.createElement("i")
      bar.append(document.createElement("b"))
      return bar
    }))
    this.onKey = (event) => {
      if (event.key === "ArrowRight") this.go(this.current + 1, [80, 60])
      if (event.key === "ArrowLeft") this.go(this.current - 1, [20, 60])
    }
    document.addEventListener("keydown", this.onKey)
    this.element.querySelectorAll(".yr-interact").forEach((el) => el.addEventListener("pointerdown", () => this.setPaused(true)))
    this.breathTimer = setInterval(() => {
      if (this.hasBreathTarget) this.breathTarget.textContent = this.breathTarget.textContent === "breathe in" ? "breathe out" : "breathe in"
    }, 4000)
    this.go(0, [50, 50])
  }

  disconnect() {
    document.removeEventListener("keydown", this.onKey)
    clearTimeout(this.timer)
    clearInterval(this.breathTimer)
    clearInterval(this.typeTimer)
    this.stopFx()
  }

  // A tap on the left third goes back, anywhere else goes on. Taps on the
  // slide's own buttons and links are theirs.
  tap(event) {
    if (event.target.closest("a, button, form, .yr-interact")) return
    const point = this.where(event)
    this.go(this.current + (point[0] < 33 ? -1 : 1), point)
  }
  togglePause() { this.setPaused(!this.paused) }

  go(index, point) {
    if (index >= this.slides.length || index < 0) return
    const slide = this.slides[index]
    if (point) {
      slide.style.setProperty("--yr-tx", `${point[0]}%`)
      slide.style.setProperty("--yr-ty", `${point[1]}%`)
    }
    this.slides.forEach((s) => s.classList.remove("is-entering"))
    slide.classList.remove("is-on")
    void slide.offsetWidth
    slide.classList.add("is-on", "is-entering")
    clearTimeout(this.offTimer)
    this.offTimer = setTimeout(() => this.slides.forEach((s) => { if (s !== slide) s.classList.remove("is-on") }), 760)

    this.current = index
    const seconds = Number(slide.dataset.dur || 7)
    this.screenTarget.style.setProperty("--yr-dur", `${seconds}s`)
    this.screenTarget.style.setProperty("--yr-chrome", getComputedStyle(slide).color)
    ;[...this.barsTarget.children].forEach((bar, n) => {
      bar.className = n < index ? "is-done" : n === index ? "is-now" : ""
      const fill = bar.firstChild
      fill.style.animation = "none"
      void fill.offsetWidth
      fill.style.animation = ""
    })

    this.stopFx()
    if (!calm()) {
      if (slide.dataset.fx === "particles") this.particles(slide.dataset.number)
      if (slide.dataset.fx === "confetti") this.confetti()
    }
    this.countUp(slide)
    if (this.hasTypedTarget && slide.contains(this.typedTarget)) this.typeOut()

    clearTimeout(this.timer)
    if (!this.paused) this.timer = setTimeout(() => this.go(this.current + 1), seconds * 1000)
  }

  setPaused(paused) {
    this.paused = paused
    this.screenTarget.classList.toggle("is-paused", paused)
    if (this.hasPauseTarget) this.pauseTarget.setAttribute("aria-label", paused ? "Play" : "Pause")
    clearTimeout(this.timer)
    if (!paused) this.timer = setTimeout(() => this.go(this.current + 1), 4000)
  }

  where(event) {
    const box = this.screenTarget.getBoundingClientRect()
    return [((event.clientX - box.left) / box.width) * 100, ((event.clientY - box.top) / box.height) * 100]
  }

  // --i on each piece that animates in turn (wrapped.css reads it).
  stagger() {
    this.element.querySelectorAll(".yr-slide").forEach((slide) => {
      slide.querySelectorAll(".yr-w").forEach((el, i) => el.style.setProperty("--i", i))
      slide.querySelectorAll(".yr-trio > div").forEach((el, i) => el.style.setProperty("--i", i))
    })
    this.element.querySelectorAll(".yr-rings i, .yr-orbit-ring i, .yr-tiles i").forEach((el) => el.style.setProperty("--i", [...el.parentNode.children].indexOf(el)))
    this.element.querySelectorAll(".yr-columns i").forEach((el, i) => {
      el.style.setProperty("--i", i)
      el.style.setProperty("--h", el.classList.contains("is-lit") ? "100%" : `${30 + ((i * 37) % 45)}%`)
    })
    this.element.querySelectorAll(".yr-strata i").forEach((el, i) => {
      el.style.setProperty("--i", i)
      el.style.setProperty("--from", `${i % 2 ? "" : "-"}120%`)
      el.style.setProperty("--w", `${55 + ((i * 29) % 45)}%`)
      el.style.setProperty("--x", `${(i * 17) % 30}%`)
    })
  }

  // Decoration made in script: the constellation, floating hearts, dust.
  decorate() {
    if (this.hasSkyTarget) {
      const count = Number(this.skyTarget.dataset.count || 0)
      const points = Array.from({ length: count }, (_, n) => {
        const angle = n * 2.4, r = 12 + ((n * 37) % 26)
        return [50 + Math.cos(angle) * r * 1.4, 30 + Math.sin(angle) * r]
      })
      const ns = "http://www.w3.org/2000/svg"
      const svg = document.createElementNS(ns, "svg")
      svg.setAttribute("viewBox", "0 0 100 100")
      svg.setAttribute("preserveAspectRatio", "xMidYMid meet")
      const add = (tag, attrs, i) => {
        const node = document.createElementNS(ns, tag)
        Object.entries(attrs).forEach(([k, v]) => node.setAttribute(k, v))
        node.style.setProperty("--i", i)
        svg.append(node)
        return node
      }
      points.forEach(([x, y], i) => add("line", { x1: 50, y1: 30, x2: x, y2: y }, i))
      points.forEach(([x, y], i) => add("circle", { cx: x, cy: y, r: 1.1 }, i))
      add("circle", { cx: 50, cy: 30, r: 2.6, class: "is-you" }, 0)
      this.skyTarget.replaceChildren(svg)
    }
    if (this.hasHeartsTarget) {
      this.heartsTarget.replaceChildren(...Array.from({ length: 14 }, (_, i) => this.dot({ "--x": `${(i * 37) % 95}%`, "--s": `${8 + (i * 7) % 10}cqw`, "--t": `${6 + (i % 5)}s`, "--dl": `-${i * 0.7}s` })))
    }
    if (this.hasDustTarget) {
      this.dustTarget.replaceChildren(...Array.from({ length: 60 }, (_, i) => this.dot({ "--x": `${(i * 53) % 100}%`, "--y": `${(i * 31) % 100}%`, "--dl": `-${(i % 7) * 0.4}s` })))
    }
  }

  dot(vars) {
    const el = document.createElement("i")
    Object.entries(vars).forEach(([k, v]) => el.style.setProperty(k, v))
    return el
  }

  countUp(slide) {
    slide.querySelectorAll("[data-count-to]").forEach((el, i) => {
      const target = Number(el.dataset.countTo)
      if (calm()) { el.textContent = target.toLocaleString("en-US"); return }
      const start = performance.now() + 300 + i * 300
      const step = (now) => {
        const k = Math.max(0, Math.min(1, (now - start) / 1300))
        el.textContent = Math.round(target * (1 - Math.pow(1 - k, 4))).toLocaleString("en-US")
        if (k < 1 && slide.classList.contains("is-on")) requestAnimationFrame(step)
      }
      requestAnimationFrame(step)
    })
  }

  typeOut() {
    const el = this.typedTarget
    const text = el.dataset.text || ""
    clearInterval(this.typeTimer)
    if (calm()) { el.textContent = text; return }
    let n = 0
    el.textContent = ""
    setTimeout(() => {
      this.typeTimer = setInterval(() => {
        el.textContent = text.slice(0, ++n)
        if (n >= text.length) clearInterval(this.typeTimer)
      }, 32)
    }, 700)
  }

  sizeFx() {
    const canvas = this.fxTarget
    const box = canvas.getBoundingClientRect()
    canvas.width = box.width * devicePixelRatio
    canvas.height = box.height * devicePixelRatio
    return canvas.getContext("2d")
  }

  stopFx() {
    cancelAnimationFrame(this.raf)
    clearTimeout(this.fxDelay)
    const canvas = this.fxTarget
    canvas.getContext("2d").clearRect(0, 0, canvas.width, canvas.height)
  }

  // The number, built from that many dots (up to 900) flying in from a burst.
  particles(number) {
    const ctx = this.sizeFx()
    const { width: w, height: h } = ctx.canvas
    const text = Number(number).toLocaleString("en-US")
    const off = document.createElement("canvas")
    off.width = w; off.height = h
    const o = off.getContext("2d")
    o.fillStyle = "#fff"
    o.font = `900 ${Math.min(w * 0.42, (w * 1.15) / text.length)}px Inter, system-ui, sans-serif`
    o.textAlign = "center"
    o.textBaseline = "middle"
    o.fillText(text, w / 2, h * 0.36)
    const data = o.getImageData(0, 0, w, h).data
    const step = Math.max(3, Math.round(w / 95))
    const spots = []
    for (let y = 0; y < h; y += step) for (let x = 0; x < w; x += step) if (data[(y * w + x) * 4 + 3] > 128) spots.push([x, y])
    const count = Math.min(Math.max(Number(number), spots.length / 2), 900, spots.length)
    const dots = Array.from({ length: count }, (_, i) => {
      const [tx, ty] = spots[Math.floor((i * spots.length) / count)] || [w / 2, h / 2]
      return { x: w / 2, y: h * 0.36, vx: (Math.random() - 0.5) * w * 0.08, vy: (Math.random() - 0.5) * h * 0.06, tx, ty }
    })
    const begin = performance.now()
    const frame = (now) => {
      const k = (now - begin) / 1800
      ctx.clearRect(0, 0, w, h)
      dots.forEach((d, i) => {
        if (k < 0.25) { d.x += d.vx; d.y += d.vy; d.vx *= 0.92; d.vy *= 0.92 } else { d.x += (d.tx - d.x) * 0.12; d.y += (d.ty - d.y) * 0.12 }
        ctx.fillStyle = PARTICLE[i % PARTICLE.length]
        ctx.beginPath()
        ctx.arc(d.x + Math.sin(now / 400 + i) * 1.2, d.y, step * 0.42, 0, 7)
        ctx.fill()
      })
      this.raf = requestAnimationFrame(frame)
    }
    this.raf = requestAnimationFrame(frame)
  }

  confetti() {
    const ctx = this.sizeFx()
    const { width: w, height: h } = ctx.canvas
    this.fxDelay = setTimeout(() => {
      const bits = Array.from({ length: 160 }, () => ({
        x: w / 2 + (Math.random() - 0.5) * w * 0.3, y: h * 0.45,
        vx: (Math.random() - 0.5) * w * 0.035, vy: -Math.random() * h * 0.03 - h * 0.008,
        r: Math.random() * 6.3, s: (4 + Math.random() * 7) * devicePixelRatio,
        c: CONFETTI[Math.floor(Math.random() * CONFETTI.length)]
      }))
      const frame = () => {
        ctx.clearRect(0, 0, w, h)
        bits.forEach((b) => {
          b.vy += h * 0.0009; b.x += b.vx; b.y += b.vy; b.vx *= 0.99; b.r += 0.15
          ctx.save(); ctx.translate(b.x, b.y); ctx.rotate(b.r)
          ctx.fillStyle = b.c
          ctx.fillRect(-b.s / 2, -b.s / 4, b.s, b.s / 2)
          ctx.restore()
        })
        if (bits.some((b) => b.y < h * 1.1)) this.raf = requestAnimationFrame(frame)
      }
      frame()
    }, 900)
  }

  pickVerse(event) {
    const button = event.currentTarget
    button.parentNode.querySelectorAll(".yr-choice").forEach((b) => {
      b.classList.toggle("is-picked", b === button)
      b.setAttribute("aria-checked", String(b === button))
    })
    const verse = button.dataset.verse
    this.cardValue = { ...this.cardValue, verse, reference: button.dataset.reference }
    if (this.hasCardVerseTarget) this.cardVerseTarget.textContent = `“${verse.length > 120 ? verse.slice(0, verse.lastIndexOf(" ", 117)) + "…" : verse}”`
    if (this.hasCardRefTarget) this.cardRefTarget.textContent = button.dataset.reference
  }

  async shareCard(event) {
    event?.preventDefault()
    try {
      const { openYearCard } = await loadCard()
      openYearCard(this.cardValue)
    } catch {
      this.say("Couldn't open the picture maker. Please try again.")
    }
  }

  // The public Year One link, for pasting anywhere the picture can't carry it.
  async copyLink(event) {
    event?.preventDefault()
    const link = this.cardValue.link
    try {
      await navigator.clipboard.writeText(link)
      this.say("Link copied. Paste it anywhere.")
    } catch {
      this.say(link, 8000)
    }
  }

  // Same flow as christmas_controller#shareStatus: draw the story card, post it.
  async shareStatus(event) {
    const form = event.target
    event.preventDefault()
    if (form.dataset.sending) return
    form.dataset.sending = "1"
    const button = form.querySelector("button")
    if (button) button.disabled = true
    this.say("Putting your Year One on your Status…")
    let image = null
    try {
      const { renderYearCard } = await loadCard()
      const canvas = await renderYearCard(this.cardValue, { format: "story" })
      image = await new Promise((resolve) => canvas.toBlob(resolve, "image/png"))
    } catch (_) { image = null }
    const body = new FormData(form)
    if (image) body.append("image", image, "year-one.png")
    let result = null
    try {
      const response = await fetch(form.action, {
        method: "POST", body, credentials: "same-origin",
        headers: { Accept: "application/json", "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content || "" }
      })
      result = await response.json().catch(() => null)
    } catch (_) { result = null }
    if (result?.ok && result.url) {
      this.say(result.message || "Shared to your Status ✓")
      window.Turbo ? window.Turbo.visit(result.url) : (location.href = result.url)
      return
    }
    this.say(result?.error || "Couldn't post your status. Check your connection and try again.", 6000)
    delete form.dataset.sending
    if (button) button.disabled = false
  }

  say(message, ms = 3500) {
    if (!this.hasStatusTarget) return
    this.statusTarget.textContent = message
    clearTimeout(this.sayTimer)
    this.sayTimer = setTimeout(() => { this.statusTarget.textContent = "" }, ms)
  }
}
