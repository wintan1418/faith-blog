import { Controller } from "@hotwired/stimulus"
import { copyText } from "../copy_text"

// Brethreign Tomorrow (/future): reveal chapters as they scroll in, light the
// media ladder step by step, drift the phones with a light parallax and fill
// the road as you read. Content is visible without this controller (the
// hidden-until-revealed styles only apply under .ft-js), and with reduced
// motion nothing moves. Everything is torn down on disconnect, so switching
// tabs in the app never stacks listeners.
export default class extends Controller {
  static targets = [ "status" ]
  static values = { title: String, url: String }

  connect() {
    this.motion = !window.matchMedia("(prefers-reduced-motion: reduce)").matches
    if (!("IntersectionObserver" in window)) return

    this.element.classList.add("ft-js")
    this.observer = new IntersectionObserver(entries => {
      entries.forEach(entry => {
        if (!entry.isIntersecting) return
        entry.target.classList.add("is-in")
        this.observer.unobserve(entry.target)
      })
    }, { rootMargin: "0px 0px -12% 0px", threshold: 0.12 })
    this.element.querySelectorAll("[data-reveal], [data-ladder]").forEach(el => this.observer.observe(el))

    this.parallax = this.motion ? [ ...this.element.querySelectorAll("[data-parallax]") ] : []
    this.road = this.element.querySelector("[data-road]")
    this.fill = this.element.querySelector("[data-road-fill]")
    this.onScroll = () => {
      if (this.frame) return
      this.frame = requestAnimationFrame(() => { this.frame = null; this.paint() })
    }
    window.addEventListener("scroll", this.onScroll, { passive: true })
    window.addEventListener("resize", this.onScroll, { passive: true })
    this.paint()
  }

  disconnect() {
    this.observer?.disconnect()
    if (this.onScroll) {
      window.removeEventListener("scroll", this.onScroll)
      window.removeEventListener("resize", this.onScroll)
    }
    if (this.frame) cancelAnimationFrame(this.frame)
    clearTimeout(this.timer)
  }

  paint() {
    const vh = window.innerHeight
    const damp = window.innerWidth < 700 ? 0.35 : 1 // gentler on phones, where things stack
    this.parallax.forEach(el => {
      const rect = el.getBoundingClientRect()
      if (rect.bottom < -200 || rect.top > vh + 200) return
      const offset = (rect.top + rect.height / 2 - vh / 2) * parseFloat(el.dataset.parallax || 0) * damp
      el.style.translate = `0 ${offset.toFixed(1)}px`
    })
    if (this.road && this.fill) {
      if (!this.motion) { this.fill.style.setProperty("--fill", 1); return }
      const rect = this.road.getBoundingClientRect()
      const progress = (vh * 0.7 - rect.top) / rect.height
      this.road.style.setProperty("--fill", Math.max(0, Math.min(1, progress)).toFixed(3))
    }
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
