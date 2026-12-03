import { Controller } from "@hotwired/stimulus"

// The homepage's motion:
// - sections rise and fade in as they come into view;
// - the member and country numbers count up when they appear;
// - the stories: three glass cards float, and every few seconds one of them
//   fades from one member's words to the next, until every story has had its
//   turn (pauses while hovered or focused, or when the tab is hidden).
// With reduced motion or without IntersectionObserver everything simply shows.
export default class extends Controller {
  static targets = ["stage", "slot", "pool", "dot"]

  connect() {
    this.calm = window.matchMedia("(prefers-reduced-motion: reduce)").matches
    if (this.calm || !("IntersectionObserver" in window)) return

    this.element.classList.add("is-animated")
    this.reveal()
    this.startStories()
  }

  disconnect() {
    this.observer?.disconnect()
    clearInterval(this.timer)
  }

  reveal() {
    const items = Array.from(this.element.querySelectorAll("[data-reveal]"))
    items.filter((el) => el.getBoundingClientRect().top > window.innerHeight * 0.9)
      .forEach((el) => el.classList.add("is-pending"))
    this.observer = new IntersectionObserver((entries) => {
      entries.forEach((entry) => {
        if (!entry.isIntersecting) return
        entry.target.classList.add("is-in")
        entry.target.querySelectorAll("[data-count-to]").forEach((n) => this.countUp(n))
        this.observer.unobserve(entry.target)
      })
    }, { rootMargin: "0px 0px -8% 0px", threshold: 0.12 })
    items.forEach((el) => this.observer.observe(el))
  }

  countUp(node) {
    const to = parseInt(node.dataset.countTo, 10)
    if (!to || node.dataset.counted) return
    node.dataset.counted = "1"
    const start = performance.now()
    const duration = 1400
    const step = (now) => {
      const t = Math.min((now - start) / duration, 1)
      const eased = 1 - Math.pow(1 - t, 3)
      node.textContent = Math.round(to * eased).toLocaleString()
      if (t < 1) requestAnimationFrame(step)
    }
    requestAnimationFrame(step)
  }

  startStories() {
    if (!this.hasPoolTarget || this.slotTargets.length === 0) return
    this.stories = Array.from(this.poolTarget.content.children)
    if (this.stories.length <= this.slotTargets.length) return

    this.next = this.slotTargets.length // the first three are already showing
    this.turn = 0
    this.paused = false
    const pause = () => { this.paused = true }
    const resume = () => { this.paused = false }
    this.stageTarget.addEventListener("mouseenter", pause)
    this.stageTarget.addEventListener("mouseleave", resume)
    this.stageTarget.addEventListener("focusin", pause)
    this.stageTarget.addEventListener("focusout", resume)
    this.timer = setInterval(() => this.swap(), 3800)
  }

  swap() {
    if (this.paused || document.hidden) return
    // On a phone only the first card shows, so that's the one that changes.
    const visible = this.slotTargets.filter((s) => s.offsetParent !== null)
    const slot = visible[this.turn % visible.length]
    this.turn += 1
    const story = this.stories[this.next % this.stories.length]
    const index = this.next % this.stories.length
    this.next += 1

    slot.classList.add("is-out")
    setTimeout(() => {
      slot.innerHTML = story.innerHTML
      slot.dataset.testimonial = story.dataset.testimonial
      slot.classList.remove("is-out")
      this.dotTargets.forEach((d, i) => d.classList.toggle("is-on", i === index))
    }, 650)
  }
}
