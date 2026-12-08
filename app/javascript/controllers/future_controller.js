import { Controller } from "@hotwired/stimulus"
import { copyText } from "../copy_text"

// Brethreign Tomorrow (/future). Reveals sections as they scroll in, runs
// only the feature chapter on screen (CSS pauses the rest), lights the
// matching icon in the sticky chapter bar, cycles one breath through a dozen
// languages, ticks the live viewer count and drifts the hero phones.
// Content is visible without this controller (hidden-until-revealed styles
// only apply under .ft-js), and with reduced motion nothing moves or cycles.
// Everything is torn down on disconnect, so tab switches never stack timers.
export default class extends Controller {
  static targets = [ "status" ]
  static values = { title: String, url: String }

  connect() {
    this.motion = !window.matchMedia("(prefers-reduced-motion: reduce)").matches
    if (!("IntersectionObserver" in window)) return
    this.element.classList.add("ft-js")

    // One-shot reveals.
    this.revealer = new IntersectionObserver(entries => {
      entries.forEach(entry => {
        if (!entry.isIntersecting) return
        entry.target.classList.add("is-in")
        this.revealer.unobserve(entry.target)
      })
    }, { rootMargin: "0px 0px -12% 0px", threshold: 0.12 })
    this.element.querySelectorAll("[data-reveal], [data-ladder]").forEach(el => this.revealer.observe(el))

    // Chapters: .is-on while on screen (animations run), .is-seen once, and
    // the sticky bar follows the chapter in the middle of the screen.
    this.chapters = [ ...this.element.querySelectorAll("[data-chapter]") ]
    this.links = new Map([ ...this.element.querySelectorAll("[data-prog-link]") ].map(a => [ a.dataset.progLink, a ]))
    this.onScreen = new IntersectionObserver(entries => {
      entries.forEach(entry => {
        entry.target.classList.toggle("is-on", entry.isIntersecting)
        if (entry.isIntersecting) entry.target.classList.add("is-seen")
        if (entry.target.dataset.chapter === "languages") entry.isIntersecting ? this.startTranslate() : this.stopTranslate()
        if (entry.target.dataset.chapter === "live") entry.isIntersecting ? this.startViewers() : this.stopViewers()
      })
    }, { threshold: 0.08 })
    this.middle = new IntersectionObserver(entries => {
      entries.forEach(entry => {
        if (!entry.isIntersecting) return
        this.links.forEach((link, id) => link.classList.toggle("is-active", id === entry.target.dataset.chapter))
      })
    }, { rootMargin: "-45% 0px -50% 0px" })
    this.chapters.forEach(ch => { this.onScreen.observe(ch); this.middle.observe(ch) })

    this.parallax = this.motion ? [ ...this.element.querySelectorAll("[data-parallax]") ] : []
    if (this.parallax.length) {
      this.onScroll = () => {
        if (this.frame) return
        this.frame = requestAnimationFrame(() => { this.frame = null; this.paint() })
      }
      window.addEventListener("scroll", this.onScroll, { passive: true })
      this.paint()
    }
  }

  disconnect() {
    this.revealer?.disconnect()
    this.onScreen?.disconnect()
    this.middle?.disconnect()
    if (this.onScroll) window.removeEventListener("scroll", this.onScroll)
    if (this.frame) cancelAnimationFrame(this.frame)
    this.stopTranslate()
    this.stopViewers()
    clearTimeout(this.timer)
  }

  paint() {
    const vh = window.innerHeight
    const damp = window.innerWidth < 700 ? 0.35 : 1
    this.parallax.forEach(el => {
      const rect = el.getBoundingClientRect()
      if (rect.bottom < -200 || rect.top > vh + 200) return
      el.style.translate = `0 ${((rect.top + rect.height / 2 - vh / 2) * parseFloat(el.dataset.parallax || 0) * damp).toFixed(1)}px`
    })
  }

  // One breath, many languages: blur out, swap, blur in.
  startTranslate() {
    if (!this.motion || this.translateTimer) return
    const box = this.element.querySelector("[data-translate]")
    if (!box) return
    try { this.languages = JSON.parse(box.querySelector("[data-translate-list]").content.textContent) } catch (_) { return }
    this.text = box.querySelector("[data-translate-text]")
    this.label = box.querySelector("[data-translate-lang]")
    this.dots = [ ...box.querySelectorAll("[data-translate-dot]") ]
    this.langIndex ||= 0
    this.translateTimer = setInterval(() => {
      this.langIndex = (this.langIndex + 1) % this.languages.length
      const [ name, code, dir, line ] = this.languages[this.langIndex]
      this.text.classList.add("is-out")
      this.swapTimer = setTimeout(() => {
        this.text.textContent = line
        this.text.lang = code
        this.text.dir = dir
        this.label.textContent = name
        this.dots.forEach((dot, i) => dot.classList.toggle("on", i === this.langIndex))
        this.text.classList.remove("is-out")
      }, 450)
    }, 2400)
  }

  stopTranslate() {
    clearInterval(this.translateTimer)
    clearTimeout(this.swapTimer)
    this.translateTimer = null
  }

  // The live stream's viewer count climbs while you watch.
  startViewers() {
    if (!this.motion || this.viewerTimer) return
    const el = this.element.querySelector("[data-viewers]")
    if (!el) return
    this.viewers ||= parseInt(el.textContent.replace(/\D/g, ""), 10) || 3412
    this.viewerTimer = setInterval(() => {
      this.viewers += Math.floor(Math.random() * 9) + 2
      el.textContent = this.viewers.toLocaleString("en")
    }, 700)
  }

  stopViewers() {
    clearInterval(this.viewerTimer)
    this.viewerTimer = null
  }

  // "Share this tour": the app's share sheet, then Web Share, then copy.
  async share() {
    const text = `${this.titleValue} ${this.urlValue}`
    try {
      const native = window.BrethreignNative
      if (typeof native?.share === "function") { native.share(text, this.titleValue); return }
      if (navigator.share) { await navigator.share({ title: this.titleValue, url: this.urlValue }); return }
    } catch (error) {
      if (error?.name === "AbortError") return
    }
    const ok = await copyText(this.urlValue)
    this.say(ok ? "Link copied. Paste it anywhere." : `Share this link: ${this.urlValue}`)
  }

  say(message) {
    if (!this.hasStatusTarget) return
    this.statusTarget.textContent = message
    clearTimeout(this.timer)
    this.timer = setTimeout(() => { this.statusTarget.textContent = "" }, 4000)
  }
}
