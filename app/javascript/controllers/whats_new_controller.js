import { Controller } from "@hotwired/stimulus"

// "What's new" walk-through: slides glide across, the emoji pops in on each one,
// and finishing (or closing) remembers it so it never shows again.
//
// Demo slides carry a short recording (shared/_whats_new_demo). Only the slide
// on screen plays; the ones beside it start loading so the swipe is instant,
// and the rest wait (preload="none"). With reduced motion nothing autoplays:
// the poster shows with a play button.
export default class extends Controller {
  static targets = ["track", "slide", "dot", "next", "back", "demo"]
  static values = { seenUrl: String }

  connect() {
    this.index = 0
    // Closing only counts as "seen" once it has really been on screen for a
    // moment: the app closes open dialogs when it moves to another page, and
    // that mustn't mark it seen before anyone read it.
    this.onClose = () => {
      this.videos().forEach(({ video }) => video.pause())
      if (this.shownAt && Date.now() - this.shownAt > 1500) this.markSeen()
    }
    this.element.addEventListener("close", this.onClose)
    this.bindSwipe()
    this.stillMotion = window.matchMedia?.("(prefers-reduced-motion: reduce)").matches
    if (this.stillMotion) this.demoTargets.forEach((demo) => demo.classList.add("is-idle"))
    this.openTimer = setTimeout(() => this.open(), 700)
  }

  // Wait for the start screen to go (longer at Christmas) and for any other
  // dialog, so it opens where it can be seen.
  open() {
    if (!this.element.isConnected || this.element.open) return
    if (document.getElementById("fc-splash") || document.querySelector("dialog[open]")) {
      this.openTimer = setTimeout(() => this.open(), 400)
      return
    }
    this.element.showModal()
    this.shownAt = Date.now()
    this.syncDemos()
  }

  disconnect() {
    clearTimeout(this.openTimer)
    this.element.removeEventListener("close", this.onClose)
    this.videos().forEach(({ video }) => video?.pause())
  }

  next() {
    if (this.index >= this.slideTargets.length - 1) return this.finish()
    this.show(this.index + 1)
  }

  prev() {
    if (this.index > 0) this.show(this.index - 1)
  }

  go(event) {
    this.show(Number(event.params.index))
  }

  show(index) {
    this.index = index
    this.trackTarget.style.transform = `translateX(-${index * 100}%)`
    this.slideTargets.forEach((s, i) => {
      s.classList.toggle("is-active", i === index)
      s.setAttribute("aria-hidden", String(i !== index))
    })
    this.dotTargets.forEach((d, i) => d.classList.toggle("is-active", i === index))
    const last = index === this.slideTargets.length - 1
    this.nextTarget.textContent = last ? "Got it" : "Next"
    this.backTarget.hidden = index === 0
    this.syncDemos()
  }

  // ── Demo recordings ─────────────────────────────────────────────
  videos() {
    return this.slideTargets.map((slide, i) => {
      const demo = slide.querySelector("[data-whats-new-target~=demo]")
      return { i, demo, video: demo?.querySelector("video") }
    }).filter(({ video }) => video)
  }

  // Play the slide on screen (from the start), load its neighbours, pause the rest.
  syncDemos() {
    const showing = this.element.open
    this.videos().forEach(({ i, demo, video }) => {
      const near = Math.abs(i - this.index) <= 1
      if (near && showing && video.preload === "none") video.preload = "metadata"
      if (i === this.index && showing) {
        if (this.stillMotion || demo.classList.contains("is-stopped")) return
        if (video.currentTime > 0 && video.paused) video.currentTime = 0
        this.playDemo(demo, video)
      } else {
        video.pause()
      }
    })
  }

  playDemo(demo, video) {
    demo.classList.remove("is-idle", "is-stopped")
    video.preload = "auto"
    video.muted = true
    const playing = video.play()
    playing?.catch?.(() => demo.classList.add("is-idle"))
  }

  // The small button (and the big one on the poster): play or pause.
  toggleDemo(event) {
    const demo = event.currentTarget.closest("[data-whats-new-target~=demo]")
    const video = demo?.querySelector("video")
    if (!video) return
    if (video.paused) {
      if (video.ended) video.currentTime = 0
      this.playDemo(demo, video)
    } else {
      demo.classList.add("is-stopped")
      video.pause()
    }
  }

  demoPlaying(event) {
    const demo = event.target.closest("[data-whats-new-target~=demo]")
    demo.classList.add("is-playing")
    demo.classList.remove("is-idle")
    demo.querySelectorAll("button").forEach((b) => b.setAttribute("aria-label", "Pause the recording"))
  }

  demoPaused(event) {
    const demo = event.target.closest("[data-whats-new-target~=demo]")
    demo.classList.remove("is-playing")
    demo.querySelectorAll("button").forEach((b) => b.setAttribute("aria-label", "Play the recording"))
  }

  // A computer recording (wider than tall) gets the screen frame, not the phone.
  fitDemo(event) {
    const video = event.target
    if (!video.videoWidth || !video.videoHeight) return
    video.closest("[data-whats-new-target~=demo]").classList.toggle("is-wide", video.videoWidth > video.videoHeight)
  }

  finish() {
    this.markSeen()
    this.element.classList.add("is-leaving")
    this.videos().forEach(({ video }) => video.pause())
    setTimeout(() => { if (this.element.open) this.element.close() }, 220)
  }

  markSeen() {
    if (this.marked) return
    this.marked = true
    const token = document.querySelector("meta[name=csrf-token]")?.content || ""
    fetch(this.seenUrlValue, { method: "POST", credentials: "same-origin", keepalive: true, headers: { "X-CSRF-Token": token } })
  }

  bindSwipe() {
    let startX = null
    this.element.addEventListener("touchstart", (e) => { startX = e.touches[0].clientX }, { passive: true })
    this.element.addEventListener("touchend", (e) => {
      if (startX === null) return
      const dx = e.changedTouches[0].clientX - startX
      startX = null
      if (Math.abs(dx) < 45) return
      dx < 0 ? this.next() : this.prev()
    }, { passive: true })
  }
}
