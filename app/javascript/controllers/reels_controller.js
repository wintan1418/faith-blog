import { Controller } from "@hotwired/stimulus"

// /reels: one full-screen video at a time, swiped (or scrolled) vertically.
// Only the reel on screen plays; the next one is fetched ahead so the swipe is
// instant. Slow connections and data saver get the lighter 480p file.
// Reels start muted (browsers block sound until a tap); the small sound icon
// (or a tap on the video) turns sound on for every reel after it. The thin line
// at the bottom shows how far in you are and can be dragged to seek.
// 12, 1.2K, 3.4M: the same short count the page renders (ReelsHelper#reel_count).
const compactCount = (n) => new Intl.NumberFormat("en", { notation: "compact", maximumSignificantDigits: 2 }).format(n)

export default class extends Controller {
  static targets = ["feed", "item", "sheet", "caption", "copy", "commentSheet", "commentFrame", "moreShare", "videoShare",
    "moreSheet", "moreViews", "moreReels", "moreReelsLabel"]
  static values = { signedIn: Boolean, signInUrl: String }

  connect() {
    this.muted = true
    this.observer = new IntersectionObserver((entries) => this.onVisible(entries), { root: this.feedTarget, threshold: 0.6 })
    this.itemTargets.forEach((item) => {
      this.observer.observe(item)
      this.watchProgress(item)
    })
    this.markLongCaptions()
    // "More" is the phone's own share sheet: the Android app's, or the browser's.
    if (this.hasMoreShareTarget && (window.BrethreignNative || navigator.share)) this.moreShareTarget.hidden = false
    // Sending the file itself needs the browser's share sheet with files (phones).
    const probe = typeof File === "function" && new File([ "" ], "reel.mp4", { type: "video/mp4" })
    if (this.hasVideoShareTarget && navigator.canShare && probe && navigator.canShare({ files: [ probe ] })) this.videoShareTarget.hidden = false
    this.onKey = (event) => this.keyNav(event)
    document.addEventListener("keydown", this.onKey)
  }

  disconnect() {
    this.observer?.disconnect()
    document.removeEventListener("keydown", this.onKey)
    this.itemTargets.forEach((item) => this.video(item).pause())
    this.stopSeek()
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

  // The bookmark: save this reel to watch again.
  async save(event) {
    const button = event.currentTarget
    if (!this.signedInValue) return window.location.assign(this.signInUrlValue)

    const response = await this.post(button.closest(".rl-item").dataset.saveUrl)
    if (!response?.ok) return
    const data = await response.json()
    button.classList.toggle("is-on", data.saved)
    button.setAttribute("aria-pressed", String(data.saved))
    button.querySelector("[data-save-label]").textContent = data.saved ? "Saved" : "Save"
  }

  // Follow the person whose reel this is. Every reel of theirs on the page updates.
  async follow(event) {
    const button = event.currentTarget
    if (!this.signedInValue) return window.location.assign(this.signInUrlValue)

    const on = button.classList.contains("is-on")
    const token = document.querySelector("meta[name='csrf-token']")?.content
    button.disabled = true
    const response = await fetch(on ? button.dataset.unfollowUrl : button.dataset.followUrl, {
      method: on ? "DELETE" : "POST", credentials: "same-origin",
      headers: { "X-CSRF-Token": token, Accept: "text/vnd.turbo-stream.html" }
    }).catch(() => null)
    button.disabled = false
    if (!response?.ok) return
    const userId = button.closest(".rl-item").dataset.userId
    this.itemTargets.filter((item) => item.dataset.userId === userId).forEach((item) => {
      const each = item.querySelector(".rl-follow")
      if (!each) return
      each.classList.toggle("is-on", !on)
      each.setAttribute("aria-pressed", String(!on))
      each.textContent = on ? "Follow" : "Following"
    })
  }

  // More: the view count, this person's other reels, copy link.
  openMore(event) {
    this.sharing = event.currentTarget.closest(".rl-item")
    const { views, author, authorReels } = this.sharing.dataset
    this.moreViewsTarget.textContent = `${views} ${views === "1" ? "view" : "views"}`
    this.moreReelsTarget.href = authorReels
    this.moreReelsLabelTarget.textContent = `More reels by ${author}`
    this.moreSheetTarget.hidden = false
  }

  // The share sheet, for the reel whose Share was tapped.
  share(event) {
    this.sharing = event.currentTarget.closest(".rl-item")
    this.sheetTarget.querySelector("[data-sheet-link=send]").href = this.sharing.dataset.sendUrl
    this.sheetTarget.querySelector("[data-sheet-link=status]").href = this.sharing.dataset.statusUrl
    this.sheetTarget.hidden = false
    // Safari only opens the share sheet straight after a tap, so the video for
    // "Send the video" is fetched now, while the person looks at the options.
    if (this.hasVideoShareTarget && !this.videoShareTarget.hidden) this.videoFile = this.fetchVideo(this.sharing)
  }

  async fetchVideo(item) {
    const response = await fetch(item.dataset.sd)
    if (!response.ok) throw new Error(`status ${response.status}`)
    return new File([ await response.blob() ], "brethreign-reel.mp4", { type: "video/mp4" })
  }

  closeSheet() {
    if (this.hasSheetTarget) this.sheetTarget.hidden = true
    if (this.hasCommentSheetTarget) this.commentSheetTarget.hidden = true
    if (this.hasMoreSheetTarget) this.moreSheetTarget.hidden = true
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

  // Out to another app. Inside our apps a new window goes nowhere, so the
  // link is opened in place and the phone hands it to WhatsApp, X or Facebook.
  async shareOut(event) {
    const { shareUrl: url, shareText: text } = this.sharing.dataset
    const words = text ? `${text} ${url}` : url
    const network = event.params.network
    if (network === "more") {
      if (window.BrethreignNative) window.BrethreignNative.share(words, "Brethreign Reels")
      else try { await navigator.share({ title: "Brethreign Reels", text, url }) } catch (_) { /* closed the sheet */ }
    } else {
      const links = {
        whatsapp: `https://api.whatsapp.com/send?text=${encodeURIComponent(words)}`,
        x: `https://twitter.com/intent/tweet?${new URLSearchParams({ text: text || "", url })}`,
        facebook: `https://www.facebook.com/sharer/sharer.php?u=${encodeURIComponent(url)}`
      }
      if (/Hotwire Native|Turbo Native/.test(navigator.userAgent)) window.location.href = links[network]
      else window.open(links[network], "_blank", "noopener")
    }
    this.closeSheet()
  }

  // The light video file goes out through the phone's share sheet, so it plays
  // where it lands; the words carry the link back to the reel. If the file
  // can't be fetched, the link is shared instead.
  async shareVideo() {
    const item = this.sharing
    const { shareUrl: url, shareText: text } = item.dataset
    const label = this.videoShareTarget.querySelector("strong")
    label.textContent = "Getting the video…"
    try {
      const file = await (this.videoFile || this.fetchVideo(item))
      await navigator.share({ files: [ file ], text: `${text ? `${text}\n` : ""}Watch more on Brethreign: ${url}` })
    } catch (error) {
      if (error?.name !== "AbortError") {
        try { await navigator.share({ title: "Brethreign Reels", text, url }) } catch (_) { /* closed */ }
      }
    }
    label.textContent = "Send the video"
    this.closeSheet()
  }

  async copyLink(event) {
    const label = event.currentTarget.querySelector("strong")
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
      const more = caption.nextElementSibling?.classList.contains("rl-more") ? caption.nextElementSibling : null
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

  async countView(item) {
    if (item !== this.current || item.dataset.viewed) return
    item.dataset.viewed = "1"
    const response = await this.post(item.dataset.viewUrl)
    if (!response?.ok) return
    const data = await response.json().catch(() => null)
    if (!data?.counted) return
    item.dataset.views = compactCount(data.views)
    const label = item.querySelector("[data-views-label]")
    if (label) label.textContent = `${item.dataset.views} ${data.views === 1 ? "view" : "views"}`
  }

  watchProgress(item) {
    const video = this.video(item)
    const bar = item.querySelector("[data-progress]")
    video.addEventListener("timeupdate", () => {
      if (video.duration && !this.seeking) bar.style.transform = `scaleX(${video.currentTime / video.duration})`
    })
    // The next reel by the same person follows on; otherwise it plays again.
    video.addEventListener("ended", () => {
      const next = this.sibling(item, 1)
      if (next && next.dataset.userId === item.dataset.userId) return next.scrollIntoView({ behavior: "smooth" })
      video.currentTime = 0
      video.play().catch(() => {})
    })
  }

  // Drag along the thin line at the bottom to move through the reel.
  seekStart(event) {
    const line = event.currentTarget
    const item = line.closest(".rl-item")
    const video = this.video(item)
    if (!video.duration) return
    event.preventDefault()
    this.seeking = { line, item, video }
    item.classList.add("is-seeking")
    this.onSeekMove = (e) => this.seekTo(e.clientX)
    this.onSeekEnd = () => this.stopSeek()
    window.addEventListener("pointermove", this.onSeekMove)
    window.addEventListener("pointerup", this.onSeekEnd, { once: true })
    window.addEventListener("pointercancel", this.onSeekEnd, { once: true })
    this.seekTo(event.clientX)
  }

  seekTo(x) {
    if (!this.seeking) return
    const { line, video, item } = this.seeking
    const box = line.getBoundingClientRect()
    const share = Math.min(1, Math.max(0, (x - box.left) / box.width))
    video.currentTime = share * video.duration
    item.querySelector("[data-progress]").style.transform = `scaleX(${share})`
  }

  stopSeek() {
    if (!this.seeking) return
    this.seeking.item.classList.remove("is-seeking")
    window.removeEventListener("pointermove", this.onSeekMove)
    window.removeEventListener("pointerup", this.onSeekEnd)
    window.removeEventListener("pointercancel", this.onSeekEnd)
    this.seeking = null
  }

  sibling(item, step) {
    return this.itemTargets[this.itemTargets.indexOf(item) + step]
  }

  keyNav(event) {
    const sheets = [ this.hasSheetTarget && this.sheetTarget, this.hasCommentSheetTarget && this.commentSheetTarget, this.hasMoreSheetTarget && this.moreSheetTarget ]
    if (sheets.some((sheet) => sheet && !sheet.hidden)) {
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
