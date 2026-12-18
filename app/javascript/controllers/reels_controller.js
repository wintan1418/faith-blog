import { Controller } from "@hotwired/stimulus"

// /reels: one full-screen video at a time, swiped (or scrolled) vertically.
// Only the reel on screen plays; the next one is fetched ahead so the swipe is
// instant. Slow connections and data saver get the lighter 480p file.
// Reels start muted (browsers block sound until a tap); one tap turns sound on
// for every reel after it.
export default class extends Controller {
  static targets = ["feed", "item", "soundHint", "sheet", "caption", "copy", "commentSheet", "commentFrame"]
  static values = { signedIn: Boolean, signInUrl: String }

  connect() {
    this.muted = true
    this.observer = new IntersectionObserver((entries) => this.onVisible(entries), { root: this.feedTarget, threshold: 0.6 })
    this.itemTargets.forEach((item) => {
      this.observer.observe(item)
      this.watchProgress(item)
    })
    this.markLongCaptions()
    this.onKey = (event) => this.keyNav(event)
    document.addEventListener("keydown", this.onKey)
  }

  disconnect() {
    this.observer?.disconnect()
    document.removeEventListener("keydown", this.onKey)
    this.itemTargets.forEach((item) => this.video(item).pause())
  }

  onVisible(entries) {
    entries.forEach((entry) => {
      const item = entry.target
      if (entry.isIntersecting) {
        this.current = item
        this.load(item)
        this.play(item)
        const next = this.itemTargets[this.itemTargets.indexOf(item) + 1]
        if (next) this.load(next, "auto")
      } else {
        this.video(item).pause()
      }
    })
  }

  load(item, preload = "auto") {
    const video = this.video(item)
    if (video.getAttribute("src")) return
    video.preload = preload
    video.src = this.lightConnection() ? item.dataset.sd : item.dataset.hd
  }

  play(item) {
    const video = this.video(item)
    video.muted = this.muted
    video.play().then(() => item.classList.remove("is-paused")).catch(() => item.classList.add("is-paused"))
    clearTimeout(this.viewTimer)
    this.viewTimer = setTimeout(() => this.countView(item), 2000)
  }

  togglePlay(event) {
    const item = event.target.closest(".rl-item")
    const video = this.video(item)
    if (this.muted) return this.toggleSound()
    if (video.paused) {
      video.play()
      item.classList.remove("is-paused")
    } else {
      video.pause()
      item.classList.add("is-paused")
    }
  }

  toggleSound() {
    this.muted = !this.muted
    this.element.classList.toggle("is-sound-on", !this.muted)
    if (this.hasSoundHintTarget) this.soundHintTarget.hidden = true
    this.itemTargets.forEach((item) => { this.video(item).muted = this.muted })
    if (this.current && this.video(this.current).paused) this.play(this.current)
  }

  async like(event) {
    const button = event.currentTarget
    if (!this.signedInValue) return window.location.assign(this.signInUrlValue)

    const item = button.closest(".rl-item")
    const response = await this.post(item.dataset.likeUrl)
    if (!response?.ok) return
    const data = await response.json()
    button.classList.toggle("is-on", data.liked)
    button.setAttribute("aria-pressed", String(data.liked))
    button.querySelector("[data-count]").textContent = data.likes
  }

  // The share sheet, for the reel whose Share was tapped.
  share(event) {
    this.sharing = event.currentTarget.closest(".rl-item")
    this.sheetTarget.querySelector("[data-sheet-link=send]").href = this.sharing.dataset.sendUrl
    this.sheetTarget.querySelector("[data-sheet-link=status]").href = this.sharing.dataset.statusUrl
    this.sheetTarget.hidden = false
  }

  closeSheet() {
    if (this.hasSheetTarget) this.sheetTarget.hidden = true
    if (this.hasCommentSheetTarget) this.commentSheetTarget.hidden = true
  }

  closeSheetOutside(event) {
    if (event.target === event.currentTarget) this.closeSheet()
  }

  // Comments open in a sheet over the reel; the video keeps playing behind.
  openComments(event) {
    const item = event.currentTarget.closest(".rl-item")
    const url = item.dataset.commentsUrl
    if (this.commentFrameTarget.getAttribute("src") === url) this.commentFrameTarget.reload()
    else this.commentFrameTarget.src = url
    this.commentSheetTarget.hidden = false
  }

  async shareOut() {
    const { shareUrl: url, shareText: text } = this.sharing.dataset
    if (navigator.share) {
      try { await navigator.share({ title: "Brethreign Reels", text, url }) } catch (_) { /* closed the sheet */ }
    } else {
      window.open(`https://wa.me/?text=${encodeURIComponent(`${text ? `${text} ` : ""}${url}`)}`, "_blank", "noopener")
    }
    this.closeSheet()
  }

  async copyLink() {
    const label = this.copyTarget.querySelector("strong")
    try {
      await navigator.clipboard.writeText(this.sharing.dataset.shareUrl)
      label.textContent = "Link copied"
    } catch (_) {
      label.textContent = this.sharing.dataset.shareUrl
    }
    setTimeout(() => { label.textContent = "Copy link"; this.closeSheet() }, 1200)
  }

  // Captions are clamped to three lines; those that don't fit get a "more".
  markLongCaptions() {
    this.captionTargets.forEach((caption) => {
      const more = caption.nextElementSibling
      if (more && caption.scrollHeight > caption.clientHeight + 2) more.hidden = false
    })
  }

  toggleCaption(event) {
    const item = event.currentTarget.closest(".rl-item")
    const more = item.querySelector(".rl-more")
    if (!more || more.hidden) return
    const open = item.classList.toggle("is-caption-open")
    more.textContent = open ? "less" : "more"
  }

  countView(item) {
    if (item !== this.current || item.dataset.viewed) return
    item.dataset.viewed = "1"
    this.post(item.dataset.viewUrl)
  }

  watchProgress(item) {
    const video = this.video(item)
    const bar = item.querySelector("[data-progress]")
    video.addEventListener("timeupdate", () => {
      if (video.duration) bar.style.transform = `scaleX(${video.currentTime / video.duration})`
    })
  }

  keyNav(event) {
    if ((this.hasSheetTarget && !this.sheetTarget.hidden) || (this.hasCommentSheetTarget && !this.commentSheetTarget.hidden)) {
      if (event.key === "Escape") this.closeSheet()
      return
    }
    if (!["ArrowDown", "ArrowUp", "j", "k", " "].includes(event.key) || !this.current) return
    if (event.target.closest("input, textarea, [contenteditable]")) return
    event.preventDefault()
    if (event.key === " ") return this.togglePlay({ target: this.current })
    const step = ["ArrowDown", "j"].includes(event.key) ? 1 : -1
    const target = this.itemTargets[this.itemTargets.indexOf(this.current) + step]
    target?.scrollIntoView({ behavior: "smooth" })
  }

  lightConnection() {
    const connection = navigator.connection
    if (!connection) return false
    return connection.saveData || /(^|-)2g|3g/.test(connection.effectiveType || "") || (connection.downlink && connection.downlink < 1.5)
  }

  post(url) {
    const token = document.querySelector("meta[name='csrf-token']")?.content
    return fetch(url, { method: "POST", headers: { "X-CSRF-Token": token, Accept: "application/json" }, credentials: "same-origin" })
      .catch(() => null)
  }

  video(item) {
    return item.querySelector("video")
  }
}
