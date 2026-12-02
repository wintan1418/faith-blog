import { Controller } from "@hotwired/stimulus"

// The homepage's motion: sections rise into view as you scroll, the member
// count counts up, the progress bar fills, the Rooms and the members' stories
// scroll past on a loop (paused on hover), and the nav firms up once you leave
// the hero. Without JavaScript, or with reduced motion, everything simply shows.
export default class extends Controller {
  static targets = ["nav", "marquee"]

  connect() {
    this.calm = window.matchMedia("(prefers-reduced-motion: reduce)").matches
    this.marqueeTargets.forEach((track) => this.loop(track))
    if (this.calm || !("IntersectionObserver" in window)) {
      this.element.querySelectorAll("[data-reveal]").forEach((el) => el.classList.add("is-in"))
    } else {
      this.element.classList.add("is-animated")
      this.observer = new IntersectionObserver((entries) => {
        entries.forEach((entry) => {
          if (!entry.isIntersecting) return
          entry.target.classList.add("is-in")
          entry.target.querySelectorAll("[data-count-to]").forEach((el) => this.count(el))
          this.observer.unobserve(entry.target)
        })
      }, { rootMargin: "0px 0px -8% 0px", threshold: 0.12 })
      this.element.querySelectorAll("[data-reveal]").forEach((el) => this.observer.observe(el))
    }
    this.onScroll = () => this.navTarget?.classList.toggle("is-solid", window.scrollY > 24)
    window.addEventListener("scroll", this.onScroll, { passive: true })
    this.onScroll()
  }

  disconnect() {
    this.observer?.disconnect()
    window.removeEventListener("scroll", this.onScroll)
  }

  // Doubles a track's items so it can scroll forever, and sets its speed by length.
  loop(track) {
    if (this.calm || track.dataset.looped) return
    const items = Array.from(track.children)
    items.forEach((item) => {
      const copy = item.cloneNode(true)
      copy.setAttribute("aria-hidden", "true")
      copy.querySelectorAll("a").forEach((a) => a.setAttribute("tabindex", "-1"))
      track.appendChild(copy)
    })
    track.dataset.looped = "1"
    track.style.setProperty("--lp-loop", `${Math.max(30, items.length * 6)}s`)
    track.closest(".lp-marquee")?.classList.add("is-looping")
  }

  count(el) {
    const to = parseInt(el.dataset.countTo, 10)
    if (!to || this.calm) return
    const start = performance.now()
    const ms = 1400
    const fmt = new Intl.NumberFormat()
    const tick = (now) => {
      const t = Math.min(1, (now - start) / ms)
      el.textContent = fmt.format(Math.round(to * (1 - Math.pow(1 - t, 3))))
      if (t < 1) requestAnimationFrame(tick)
    }
    requestAnimationFrame(tick)
  }
}
