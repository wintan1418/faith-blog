import { Controller } from "@hotwired/stimulus"
import { markSeen } from "../status_seen"
import { loadYouTube, soundWanted, rememberSound } from "../status_youtube"

// Full-screen status viewer. Tap right/left for next/previous, hold to pause,
// swipe sideways to change person, swipe down to close; arrow keys and Escape
// on a computer. Views are recorded as each status is shown. Your own
// statuses show who saw them, a share-to-WhatsApp-Status button and delete.
// Others' statuses get a WhatsApp-style bar: a Reply pill (focusing it opens
// the reactions above it), a heart, and reshare to your own status, with
// quick replies that fit the status above it. A prayer request swaps the bar
// for one big "I'm praying". A verse in the words becomes a "Read the
// chapter" chip. Swipe up on your own for its insights.
const PHOTO_MS = 7000
const SONG_MS = 30000 // a song status plays about 30 seconds of its clip
const YT_ERRORS = [ 2, 5, 100, 101, 150 ] // bad id, HTML5 error, removed, embedding not allowed
const HOLD_MS = 220
const SWIPE_X = 60
const SWIPE_DOWN = 90
// One-tap replies that fit the status (sent as a normal reply).
const QUICK_REPLIES = {
  verse: [ "🙏 Amen", "Needed this today", "Thank you for sharing" ],
  grateful: [ "🙏 Amen", "Love this", "Thank God!" ],
  win: [ "Congrats! 🎉", "So proud of you", "🔥🔥" ],
  open_to_work: [ "I'll keep an eye out", "Praying it comes soon 🙏", "Sharing with my network" ],
  hiring: [ "Interested!", "I know someone", "Sharing this" ],
  scripture: [ "🙏 Amen", "Needed this today", "So true" ],
  photo: [ "😍 Love this", "Beautiful", "🔥" ],
  shared: [ "Thanks for sharing", "Love this", "🙌" ],
  text: [ "❤️ Love this", "So true", "🙌" ]
}
const REPORT_REASONS = [ "Spam or a scam", "Nudity or sexual content", "Harassment or hate", "False information", "Something else" ]

export default class extends Controller {
  static targets = [ "data", "stage" ]

  connect() {
    this.payload = JSON.parse(this.dataTarget.textContent)
    this.authors = this.payload.authors.filter(a => a.statuses.length)
    this.viewed = new Set()
    this.reduced = window.matchMedia?.("(prefers-reduced-motion: reduce)").matches
    this.paused = 0 // a count: the hold, an open sheet, typing and a hidden tab can each pause it
    this.locate()
    this.onKey = this.key.bind(this)
    this.onVisibility = () => document.hidden ? this.pause("hidden") : this.resume("hidden")
    document.addEventListener("keydown", this.onKey)
    document.addEventListener("visibilitychange", this.onVisibility)
    document.documentElement.classList.add("st-viewer-open")
    this.reasons = new Set()
    // Browsers only allow sound after a tap: soundtracks start muted until the
    // first tap anywhere in the viewer, then stay on (per visit).
    this.muted = !soundWanted()
    this.audio = new Audio()
    this.audio.loop = true
    this.audio.preload = "auto"
    this.onFirstTap = () => {
      if (!this.muted) return
      if (this.status?.track) this.setMuted(false)
      if (this.status?.song?.youtubeId) this.unmuteSong()
    }
    this.element.addEventListener("pointerup", this.onFirstTap, { once: true })
    this.render()
    if (this.payload.toast) setTimeout(() => this.say(this.payload.toast), 150)
    this.element.focus({ preventScroll: true })
  }

  disconnect() {
    this.stopSound()
    this.stopSong()
    cancelAnimationFrame(this.frame)
    clearTimeout(this.holdTimer)
    document.removeEventListener("keydown", this.onKey)
    document.removeEventListener("visibilitychange", this.onVisibility)
    document.documentElement.classList.remove("st-viewer-open")
  }

  // Where to start: the status asked for, else this person's first unseen one.
  locate() {
    this.a = 0
    this.s = 0
    const wanted = this.payload.start
    if (wanted) {
      this.authors.forEach((author, ai) => author.statuses.forEach((status, si) => {
        if (status.id === wanted) { this.a = ai; this.s = si }
      }))
      return
    }
    const first = this.authors[0]
    if (!first.mine) {
      const unseen = first.statuses.findIndex(st => !st.seen)
      this.s = unseen === -1 ? 0 : unseen
    }
  }

  get author() { return this.authors[this.a] }
  get status() { return this.author.statuses[this.s] }

  // ── Drawing ─────────────────────────────────────────────────────────

  render(turn = null) {
    cancelAnimationFrame(this.frame)
    this.stopReel()
    this.reasons.clear()
    this.paused = 0
    const author = this.author
    const status = this.status
    const frame = el("div", { class: "st-v-frame", "data-testid": "status-frame", "data-status-id": status.id })
    // Changing person turns like a cube, as on WhatsApp and Instagram.
    if (turn && !this.reduced) {
      frame.classList.add(`is-turn-${turn}`)
      frame.addEventListener("animationend", () => frame.classList.remove(`is-turn-${turn}`), { once: true })
    }

    const bars = el("div", { class: "st-v-bars", "aria-hidden": "true" })
    this.fill = null
    author.statuses.forEach((_, i) => {
      const fill = el("i")
      fill.style.transform = `scaleX(${i < this.s ? 1 : 0})`
      if (i === this.s) this.fill = fill
      bars.append(el("span", { class: "st-v-bar" }, [ fill ]))
    })

    const head = el("header", { class: "st-v-head" }, [
      el("button", { type: "button", class: "st-v-btn st-v-back", "aria-label": "Close", "data-testid": "status-close", onclick: () => this.close() }, [ icon("back") ]),
      avatar(author, 38),
      el("div", { class: "st-v-who" }, [
        el("strong", { text: author.mine ? "You" : author.name }),
        el("span", { text: [ status.ago, status.audience ].filter(Boolean).join(" · ") }),
        status.resharedFrom ? el("span", { class: "st-v-from", "data-testid": "status-reshared-from", text: `Shared from ${status.resharedFrom}` }) : null
      ]),
      status.track ? this.soundButton() : null,
      el("button", { type: "button", class: "st-v-btn", "aria-label": "More", "data-testid": "status-more", onclick: () => this.openMenu() }, [ icon("more") ])
    ])

    this.media = el("div", { class: "st-v-media" })
    this.media.append(status.kind === "photo" ? this.photo(status) : status.kind === "shared" ? this.sharedCard(status) : this.text(status))
    if (status.track) this.media.append(el("div", { class: "st-v-track", "aria-hidden": "true" }, [ el("span", { text: "♪" }), el("span", { text: status.track.title }) ]))
    this.stopSong()
    if (status.song?.youtubeId) {
      this.media.classList.add("has-player")
      this.media.append(this.songTile(status))
    } else if (status.song) {
      this.media.append(this.songCard(status.song))
    }
    this.bindGestures(this.media)

    const shadeTop = el("div", { class: "st-v-shade is-top", "aria-hidden": "true" })
    const shadeBottom = el("div", { class: "st-v-shade is-bottom", "aria-hidden": "true" })
    this.scrim = el("div", { class: "st-v-scrim", "aria-hidden": "true", onclick: () => this.closeReply() })
    this.frameEl = frame
    const nextAuthor = author.mine ? null : this.authors[this.a + 1]
    const peek = nextAuthor ? el("button", {
      type: "button", class: "st-v-peek", "aria-label": `Next: ${nextAuthor.name}`, "data-testid": "status-peek",
      onclick: () => this.nextAuthor()
    }, [ avatar(nextAuthor, 30) ]) : null
    frame.append(this.media, shadeTop, shadeBottom, bars, head, this.scrim, peek, author.mine ? this.mineFoot(status) : this.othersFoot(author, status))
    this.sheet = el("div", { class: "st-v-sheet", hidden: true, role: "dialog", "aria-modal": "true" })
    frame.append(this.sheet)
    this.toast = el("div", { class: "st-v-toast", role: "status", "aria-live": "polite" })
    frame.append(this.toast)
    this.stageTarget.replaceChildren(frame)
    const foot = frame.querySelector(".st-v-foot")
    frame.style.setProperty("--st-foot-h", `${foot ? foot.offsetHeight : 0}px`)

    this.markViewed(status)
    this.playSound(status)
    this.prefetch()
    if (status.song?.youtubeId) {
      this.duration = SONG_MS
      if (status.kind === "photo") this.waitForPhoto()
      else this.start()
    } else if (status.kind === "photo") {
      this.duration = PHOTO_MS
      this.waitForPhoto()
    } else if (this.reelVideo) {
      this.duration = Math.min(90, status.shared.seconds || 15) * 1000
      this.waitForReel()
    } else {
      this.duration = readingTime(status.body)
      this.start()
    }
  }

  // Text: the type steps down as the status gets longer. If it still doesn't
  // fit, it's clamped with a fade and a "See more" that opens the full text in
  // a scrollable panel over the same background (the timer waits meanwhile).
  text(status) {
    const card = el("div", { class: "st-v-text", "data-font": status.font, "data-size": sizeFor(status.body) })
    card.style.background = status.background
    card.style.color = status.color
    const body = el("div", { class: "st-v-text-body" }, [
      status.cardLabel ? el("span", { class: "st-v-card-label", "data-testid": "status-card-label", text: status.cardLabel }) : null,
      el("p", { text: status.body || "" }),
      status.verse ? this.verseChip(status.verse) : null
    ])
    card.append(body)
    requestAnimationFrame(() => {
      if (body.scrollHeight <= body.clientHeight + 2) return
      card.classList.add("is-clamped")
      const toggle = el("button", {
        type: "button", class: "st-v-seemore", "data-testid": "status-see-more", text: "See more",
        onpointerdown: (e) => e.stopPropagation(), onpointerup: (e) => e.stopPropagation(),
        onclick: (e) => {
          e.stopPropagation()
          const open = card.classList.toggle("is-open")
          toggle.textContent = open ? "See less" : "See more"
          toggle.dataset.testid = open ? "status-see-less" : "status-see-more"
          body.scrollTop = 0
          open ? this.pause("seemore") : this.resume("seemore")
        }
      })
      card.append(toggle)
    })
    // Scrolling the open panel must not count as a tap or swipe.
    body.addEventListener("pointerdown", (e) => { if (card.classList.contains("is-open")) e.stopPropagation() })
    body.addEventListener("pointerup", (e) => { if (card.classList.contains("is-open")) e.stopPropagation() })
    return card
  }

  // "Psalm 46:10 · Read the chapter": opens the passage (pauses the status).
  verseChip(verse) {
    const chip = el("a", { class: "st-v-verse", href: verse.url, "data-turbo": "true", "data-testid": "status-verse",
                           onpointerdown: (e) => e.stopPropagation(), onpointerup: (e) => e.stopPropagation() }, [
      icon("book"), el("span", { text: `${verse.label} · Read the chapter` })
    ])
    chip.addEventListener("click", () => { this.stopSound(); this.stopSong() })
    return chip
  }

  // A breath someone put on their status: a card that opens the breath, and
  // their caption under it. If this viewer can't see the breath (deleted, or
  // its room went private) a quiet notice shows instead.
  sharedCard(status) {
    const stage = el("div", { class: "st-v-shared" })
    const c = status.shared
    if (c?.type === "Reel") return this.sharedReel(status, c)
    if (!c) {
      stage.append(el("p", { class: "st-v-shared-gone", text: "This breath isn't available any more." }))
      return stage
    }
    const head = el("div", { class: "st-shared-head" }, [
      c.avatar ? el("img", { class: "st-shared-av", src: c.avatar, alt: "", width: 40, height: 40 })
               : (() => { const s = el("span", { class: "st-shared-av is-initial", text: c.initial }); if (c.tint) s.setAttribute("style", c.tint); return s })(),
      el("strong", { text: c.author })
    ])
    const card = el("a", {
      class: "st-shared-card", href: c.url, "data-testid": "status-shared-card", "data-turbo": "true",
      onpointerdown: (e) => e.stopPropagation(), onpointerup: (e) => e.stopPropagation()
    }, [
      head,
      c.title ? el("p", { class: "st-shared-title", text: c.title }) : null,
      c.excerpt ? el("p", { class: "st-shared-excerpt", text: c.excerpt }) : null,
      c.image ? el("img", { class: "st-shared-img", src: c.image, alt: "", loading: "lazy", crossorigin: "anonymous" }) : null,
      el("span", { class: "st-shared-open", text: "Tap to open" })
    ])
    card.addEventListener("click", () => this.stopSound())
    stage.append(card)
    if (status.body) stage.append(el("p", { class: "st-v-shared-caption", text: status.body }))
    return stage
  }

  // A shared reel plays full size, with sound when the browser allows it; the
  // status lasts as long as the reel. "Watch on Reels" opens it in the player.
  sharedReel(status, c) {
    const video = el("video", { class: "st-v-reel", src: c.video, poster: c.image || null, playsinline: true, preload: "auto",
                                "data-testid": "status-reel", "aria-label": c.excerpt || `Reel by ${c.author}` })
    this.reelVideo = video
    this.reelSoundButton = el("button", {
      type: "button", class: "st-v-reel-sound", hidden: true, "data-testid": "status-reel-sound",
      onpointerdown: (e) => e.stopPropagation(), onpointerup: (e) => e.stopPropagation(),
      onclick: () => { video.muted = false; video.play().catch(() => {}); this.reelSoundButton.hidden = true }
    }, [ el("span", { text: "Tap for sound" }) ])
    const open = el("a", { class: "st-v-reel-open", href: c.url, "data-turbo": "true",
                           onpointerdown: (e) => e.stopPropagation(), onpointerup: (e) => e.stopPropagation() },
                    [ el("span", { text: `${c.author} · Watch on Reels` }) ])
    open.addEventListener("click", () => this.stopReel())
    return el("div", { class: "st-v-reel-stage" }, [
      video, this.reelSoundButton, open, status.body ? el("p", { class: "st-v-shared-caption", text: status.body }) : null
    ])
  }

  // Wait until the reel can play (at most 8 seconds), then start it and the bar together.
  waitForReel() {
    const video = this.reelVideo
    this.pause("loading")
    const go = () => {
      clearTimeout(timer)
      if (video !== this.reelVideo) return
      if (video.duration) this.duration = Math.min(90, video.duration) * 1000
      this.resume("loading")
      if (!this.started) this.start()
      video.play().catch(() => {
        // The browser won't start it with sound: play muted and offer the sound.
        video.muted = true
        video.play().catch(() => {})
        this.reelSoundButton?.removeAttribute("hidden")
      })
    }
    const timer = setTimeout(go, 8000)
    if (video.readyState >= 3) go()
    else video.addEventListener("canplay", go, { once: true })
  }

  stopReel() {
    if (!this.reelVideo) return
    this.reelVideo.pause()
    this.reelVideo.removeAttribute("src")
    this.reelVideo.load()
    this.reelVideo = null
  }

  // WhatsApp-style: the photo uses the whole screen. A photo shaped about
  // like the screen fills it edge to edge; any other shape shows whole, on a
  // soft blurred copy of itself. The caption sits over the bottom, above the
  // reply bar, on a shade.
  photo(status) {
    const box = el("div", { class: "st-v-photo" })
    if (status.placeholder) box.append(el("img", { class: "st-v-backdrop", alt: "", src: status.placeholder, "aria-hidden": "true", "data-testid": "status-backdrop" }))
    else box.append(el("div", { class: "st-v-backdrop is-plain", "aria-hidden": "true", "data-testid": "status-backdrop" }))
    // crossorigin: the same copy can then be drawn for "Share to WhatsApp Status".
    this.img = el("img", { class: "st-v-img", alt: status.body ? `Photo: ${status.body}` : "Photo", decoding: "async", crossorigin: "anonymous" })
    if (status.width && status.height) { this.img.width = status.width; this.img.height = status.height }
    this.img.src = status.image
    box.append(this.img)
    requestAnimationFrame(() => this.fitPhoto(box, status))
    if (status.body) box.append(this.caption(status.body, status.verse))
    return box
  }

  // Fill the screen when cropping would lose little: a phone-shaped photo
  // (9:16, 3:4 on a tablet) loses a sliver at the sides, as on Instagram.
  // Anything else (landscape, panoramas, squares) shows whole.
  fitPhoto(box, status) {
    const w = status.width || this.img.naturalWidth
    const h = status.height || this.img.naturalHeight
    if (!w || !h || !box.clientWidth || !box.clientHeight) return
    const ratio = (w / h) / (box.clientWidth / box.clientHeight)
    box.classList.toggle("is-fill", ratio > 0.85 && ratio < 1.25)
  }

  caption(text, verse = null) {
    const p = el("p", { class: "st-v-caption-text", text })
    const band = el("div", { class: "st-v-caption", "data-testid": "status-caption" }, [ verse ? this.verseChip(verse) : null, p ])
    // Scrolling an opened caption must not count as a tap or swipe.
    band.addEventListener("pointerdown", (e) => { if (band.classList.contains("is-open")) e.stopPropagation() })
    band.addEventListener("pointerup", (e) => { if (band.classList.contains("is-open")) e.stopPropagation() })
    requestAnimationFrame(() => {
      if (p.scrollHeight <= p.clientHeight + 2) return
      const more = el("button", { type: "button", class: "st-v-more", "data-testid": "status-caption-more", text: "more",
        onpointerdown: (e) => e.stopPropagation(), onpointerup: (e) => e.stopPropagation(),
        onclick: (e) => {
          e.stopPropagation()
          const open = band.classList.toggle("is-open")
          more.textContent = open ? "less" : "more"
          open ? this.pause("caption") : this.resume("caption")
        } })
      band.append(more)
    })
    return band
  }

  waitForPhoto() {
    const img = this.img
    const go = () => { img.classList.add("is-in"); this.start() }
    if (img.complete && img.naturalWidth) return go()
    this.pause("loading")
    const done = () => { clearTimeout(timer); img.classList.add("is-in"); this.resume("loading"); if (!this.started) this.start() }
    const timer = setTimeout(done, 8000)
    img.addEventListener("load", done, { once: true })
    img.addEventListener("error", done, { once: true })
    this.started = false
  }

  othersFoot(author, status) {
    if (status.card === "pray" && !this.prayReply) return this.prayFoot(author, status)
    const foot = el("footer", { class: "st-v-foot" })
    // The reactions tray: slides up over a dimmed status while you reply.
    const tray = el("div", { class: "st-v-tray", role: "group", "aria-label": "React" })
    this.payload.reactions.forEach(r => {
      const on = status.myReaction === r.kind
      tray.append(el("button", {
        type: "button", class: `st-v-react${on ? " is-on" : ""}`,
        "aria-pressed": String(on), "aria-label": r.label || `React ${r.mark}`, "data-kind": r.kind,
        "data-testid": `status-react-${r.kind}`, onclick: (e) => { this.react(r, e.currentTarget); this.closeReply() }
      }, [ el("span", { class: "st-v-react-mark", text: r.mark }), r.label ? el("small", { text: r.label }) : null ]))
    })
    foot.append(tray)

    if (author.canReply) {
      const picks = QUICK_REPLIES[status.card] || (status.verse && QUICK_REPLIES.scripture) || QUICK_REPLIES[status.kind] || QUICK_REPLIES.text
      foot.append(el("div", { class: "st-v-quick", role: "group", "aria-label": "Quick replies", "data-testid": "status-quick-replies" },
        picks.map(text => el("button", { type: "button", class: "st-v-quick-btn", text, onclick: (e) => this.quickReply(text, e.currentTarget) }))))
    }

    const bar = el("div", { class: "st-v-bar-row" })
    if (author.canReply) {
      const input = el("input", { type: "text", class: "st-v-reply-input", placeholder: "Reply…", maxlength: "1000", enterkeyhint: "send",
                                  "aria-label": `Reply to ${author.name}`, "data-testid": "status-reply-input",
                                  onfocus: () => this.openReply(), oninput: () => this.syncSend(input) })
      this.sendBtn = el("button", { type: "submit", class: "st-v-send", "aria-label": "Send reply", "data-testid": "status-reply-send", hidden: true }, [ icon("send") ])
      bar.append(el("form", { class: "st-v-reply", onsubmit: (e) => { e.preventDefault(); this.reply(input) } }, [
        el("button", { type: "button", class: "st-v-emoji", "aria-label": "Reactions", "data-testid": "status-open-reactions",
                       onclick: () => this.frameEl.classList.contains("is-replying") ? this.closeReply() : this.openReply() }, [ icon("smile") ]),
        input, this.sendBtn
      ]))
    } else {
      bar.append(el("button", { type: "button", class: "st-v-reply is-react-only", "data-testid": "status-open-reactions",
                                onclick: () => this.openReply() }, [ icon("smile"), el("span", { text: "Reactions only. Connect to reply." }) ]))
    }
    this.heartBtn = el("button", { type: "button", class: "st-v-icon-btn st-v-heart", "data-testid": "status-heart",
                                   onclick: (e) => this.react(this.payload.reactions.find(r => r.kind === "heart"), e.currentTarget) })
    bar.append(this.heartBtn)
    if (author.canReshare && status.reshareable) {
      bar.append(el("button", { type: "button", class: "st-v-icon-btn", "aria-label": "Reshare to your status", "data-testid": "status-reshare",
                                onclick: () => this.openReshare() }, [ icon("reshare") ]))
    }
    foot.append(bar)
    this.paintHeart(status)
    return foot
  }

  // A prayer request: one big "I'm praying" (the 🙏 reaction, so they're
  // told), how many are praying, and a button for a written reply instead.
  prayFoot(author, status) {
    const count = el("p", { class: "st-v-praying", "data-testid": "status-praying" })
    const button = el("button", { type: "button", class: "st-v-pray", "data-testid": "status-pray-btn",
                                  onclick: (e) => this.react(this.payload.reactions.find(r => r.kind === "prayed"), e.currentTarget) })
    this.prayEls = { count, button, statusId: status.id, base: (status.praying || 0) - (status.myReaction === "prayed" ? 1 : 0) }
    const row = el("div", { class: "st-v-bar-row" }, [
      button,
      author.canReply ? el("button", { type: "button", class: "st-v-icon-btn is-glass", "aria-label": `Write to ${author.name}`, "data-testid": "status-pray-write",
                                       onclick: () => { this.prayReply = true; this.render(); this.prayReply = false; this.openReply(); this.frameEl.querySelector(".st-v-reply-input")?.focus() } }, [ icon("chat") ]) : null
    ])
    this.paintPraying(status)
    return el("footer", { class: "st-v-foot is-pray" }, [ count, row ])
  }

  paintPraying(status) {
    if (!this.prayEls || this.prayEls.statusId !== status.id) return
    const { count, button, base } = this.prayEls
    const mine = status.myReaction === "prayed"
    const others = Math.max(0, base)
    button.classList.toggle("is-on", mine)
    button.setAttribute("aria-pressed", String(mine))
    button.textContent = mine ? "🙏 You're praying" : "🙏 I'm praying"
    count.textContent = mine
      ? (others ? `You and ${others} ${others === 1 ? "other" : "others"} are praying` : "You're praying for them")
      : (others ? `${others} ${others === 1 ? "person is" : "people are"} praying` : "Be the first to pray")
  }

  async quickReply(text, button) {
    button.disabled = true
    try {
      const res = await this.post(`/statuses/${this.status.id}/reply`, { body: text })
      const json = await res.json()
      if (!res.ok || !json.ok) throw new Error(json.error || "Couldn't send")
      button.classList.add("is-sent")
      this.say("Reply sent ✓")
    } catch (error) {
      this.say(error.message || "Couldn't send. Try again.")
    } finally {
      button.disabled = false
    }
  }

  openReply() {
    if (!this.frameEl || this.frameEl.classList.contains("is-replying")) return
    this.frameEl.classList.add("is-replying")
    this.pause("typing")
  }

  closeReply() {
    if (!this.frameEl?.classList.contains("is-replying")) return
    this.frameEl.classList.remove("is-replying")
    const input = this.frameEl.querySelector(".st-v-reply-input")
    if (input && document.activeElement === input) input.blur()
    this.resume("typing")
  }

  syncSend(input) {
    const has = input.value.trim().length > 0
    if (this.sendBtn) this.sendBtn.hidden = !has
    if (this.heartBtn) this.heartBtn.hidden = has
  }

  // The heart shows your reaction when you've made one (any of them).
  paintHeart(status) {
    if (!this.heartBtn) return
    const mine = this.payload.reactions.find(r => r.kind === status.myReaction)
    this.heartBtn.classList.toggle("is-on", !!mine)
    this.heartBtn.setAttribute("aria-pressed", String(status.myReaction === "heart"))
    this.heartBtn.setAttribute("aria-label", mine ? `Your reaction: ${mine.label || mine.mark}` : "Love this status")
    this.heartBtn.replaceChildren(mine ? el("span", { class: "st-v-heart-mark", text: mine.mark }) : icon("heart"))
  }

  mineFoot(status) {
    return el("footer", { class: "st-v-foot is-mine" }, [
      el("button", { type: "button", class: "st-v-seen", "data-testid": "status-seen-by", "aria-label": `Seen by ${status.views || 0}. Swipe up for insights`,
                     onclick: () => this.openViewers() }, [
        icon("up"),
        el("span", { class: "st-v-seen-line" }, [
          icon("eye"), el("span", { text: String(status.views || 0) }),
          status.reactionsCount ? el("span", { class: "st-v-seen-reacts", text: `· ${status.reactionsCount} ${status.reactionsCount === 1 ? "reaction" : "reactions"}` }) : null
        ])
      ]),
      el("button", { type: "button", class: "st-v-icon-btn st-v-wa", "aria-label": "Share to WhatsApp Status", "data-testid": "status-share-wa",
                     onclick: () => this.shareToWhatsApp() }, [ icon("share") ])
    ])
  }

  // ── Reshare to your own status ─────────────────────────────────────

  openReshare() {
    const status = this.status
    const pick = (audience, label, hint) => el("button", { type: "button", class: "st-v-item", "data-testid": `status-reshare-${audience}`,
                                                          onclick: () => this.reshare(status, audience) }, [
      icon("reshare"), el("span", { class: "st-v-item-text" }, [ el("span", { text: label }), el("small", { text: hint }) ])
    ])
    this.openSheet("Reshare to your status", [
      el("p", { class: "st-v-sheet-text", text: `It goes on your status for 24 hours, marked “Shared from ${status.resharedFrom || this.author.name}”.` }),
      pick("followers", "Followers and connections", "Everyone who sees your statuses"),
      pick("connections", "Connections only", "People you're connected with"),
      pick("close_friends", "Close friends", "Your Close friends list")
    ])
  }

  async reshare(status, audience) {
    try {
      const res = await this.post(`/statuses/${status.id}/reshare`, { audience })
      const json = await res.json()
      if (!res.ok || !json.ok) throw new Error(json.error || "Couldn't reshare")
      this.closeSheet()
      this.say("Added to your status ✓")
    } catch (error) {
      this.closeSheet()
      this.say(error.message || "Couldn't reshare. Try again.")
    }
  }

  // ── Timing ─────────────────────────────────────────────────────────

  start() {
    this.started = true
    this.elapsed = 0
    this.last = performance.now()
    const tick = (now) => {
      if (!this.paused) this.elapsed += now - this.last
      this.last = now
      const p = Math.min(1, this.elapsed / this.duration)
      if (this.fill) this.fill.style.transform = `scaleX(${p})`
      if (p >= 1) return this.next()
      this.frame = requestAnimationFrame(tick)
    }
    this.frame = requestAnimationFrame(tick)
  }

  pause(reason) {
    if (reason === "hold" || reason === "hidden") { this.audio?.pause(); this.reelVideo?.pause() }
    this.reasons.add(reason)
    this.paused = this.reasons.size
    this.element.classList.toggle("is-paused", this.reasons.has("hold"))
    if (reason !== "loading") this.syncSong()
  }

  resume(reason) {
    if ((reason === "hold" || reason === "hidden") && this.status?.track && this.audio?.src) this.audio.play().catch(() => {})
    if ((reason === "hold" || reason === "hidden") && this.reelVideo && this.started) this.reelVideo.play().catch(() => {})
    this.reasons.delete(reason)
    this.paused = this.reasons.size
    this.element.classList.toggle("is-paused", this.reasons.has("hold"))
    if (reason !== "loading") this.syncSong()
  }

  next() {
    if (this.s < this.author.statuses.length - 1) { this.s += 1; return this.render() }
    this.nextAuthor()
  }

  prev() {
    if (this.s > 0) { this.s -= 1; return this.render() }
    if (this.a > 0) {
      this.a -= 1
      this.s = this.author.statuses.length - 1
      return this.render()
    }
    this.render() // first status: start it again
  }

  nextAuthor() {
    if (this.a >= this.authors.length - 1) return this.close()
    this.a += 1
    const unseen = this.author.statuses.findIndex(st => !st.seen && !this.viewed.has(st.id))
    this.s = unseen === -1 ? 0 : unseen
    this.render("next")
  }

  prevAuthor() {
    if (this.a === 0) return this.render()
    this.a -= 1
    this.s = 0
    this.render("prev")
  }

  close() {
    this.stopReel()
    this.stopSound()
    this.stopSong()
    cancelAnimationFrame(this.frame)
    const sameSite = document.referrer && new URL(document.referrer, location.href).origin === location.origin
    const turboBack = (history.state?.turbo?.restorationIndex || 0) > 0 // came here by a link on our site
    // In the apps, visiting the previous screen's address (the inbox, where the
    // strip is) pops back to it; history.back would swap the page inside this screen.
    if (/Hotwire Native|Turbo Native/.test(navigator.userAgent) && window.Turbo) window.Turbo.visit("/inbox")
    else if ((sameSite || turboBack) && history.length > 1) history.back()
    else if (window.Turbo) window.Turbo.visit("/inbox")
    else location.href = "/inbox"
  }

  // ── Sound ──────────────────────────────────────────────────────────

  soundButton() {
    this.soundBtn = el("button", {
      type: "button", class: "st-v-btn st-v-sound", "data-testid": "status-sound",
      "aria-label": this.muted ? "Turn sound on" : "Mute", "aria-pressed": String(!this.muted),
      onclick: (e) => { e.stopPropagation(); this.setMuted(!this.muted) }
    }, [ icon(this.muted ? "soundOff" : "soundOn") ])
    return this.soundBtn
  }

  setMuted(muted) {
    this.muted = muted
    this.audio.muted = muted
    if (!muted && this.audio.src && this.audio.paused) this.audio.play().catch(() => {})
    if (this.soundBtn) {
      this.soundBtn.replaceChildren(icon(muted ? "soundOff" : "soundOn"))
      this.soundBtn.setAttribute("aria-label", muted ? "Turn sound on" : "Mute")
      this.soundBtn.setAttribute("aria-pressed", String(!muted))
    }
    this.element.dataset.sound = muted ? "off" : "on"
  }

  playSound(status) {
    if (!status.track) return this.stopSound()
    const src = new URL(status.track.url, location.origin).href
    if (this.audio.src !== src) {
      this.audio.src = src
    }
    this.audio.muted = this.muted
    const start = () => { try { this.audio.currentTime = status.trackStart || 0 } catch (_) { /* not seekable yet */ } }
    if (this.audio.readyState >= 1) start()
    else this.audio.addEventListener("loadedmetadata", start, { once: true })
    this.audio.play().catch(() => {}) // muted autoplay is allowed; unmuted waits for the tap
    this.element.dataset.sound = this.muted ? "off" : "on"
  }

  stopSound() {
    if (!this.audio) return
    this.audio.pause()
    this.audio.removeAttribute("src")
    this.audio.load()
  }

  // ── Song (YouTube's own player, visible, at least 200x200 as YouTube asks) ──

  songTile(status) {
    const song = status.song
    const holder = el("div", { class: "st-v-yt-player", id: `st-yt-${status.id}-${Date.now()}` })
    this.songChip = el("button", {
      type: "button", class: "st-v-yt-sound", "data-testid": "status-song-sound", hidden: !this.muted,
      onpointerdown: (e) => e.stopPropagation(), onpointerup: (e) => e.stopPropagation(),
      onclick: (e) => { e.stopPropagation(); this.unmuteSong() }
    }, [ el("span", { text: "🔊", "aria-hidden": "true" }), el("span", { text: "Tap for sound" }) ])
    const tile = el("div", { class: "st-v-yt", "data-testid": "status-song-tile",
                             onpointerdown: (e) => e.stopPropagation(), onpointerup: (e) => e.stopPropagation() }, [
      el("div", { class: "st-v-yt-frame" }, [ holder, this.songChip ]),
      el("div", { class: "st-v-yt-meta" }, [
        el("strong", { text: song.title || "Now playing" }),
        song.artist ? el("span", { text: song.artist }) : null,
        el("a", { class: "st-v-yt-link", href: song.url, target: "_blank", rel: "noopener noreferrer", text: "Open on YouTube" })
      ])
    ])
    this.songTileEl = tile
    this.startSong(holder, song)
    return tile
  }

  async startSong(holder, song) {
    const token = (this.songToken = Symbol("song"))
    let YT
    try { YT = await loadYouTube() } catch (_) { return this.songFailed() }
    if (token !== this.songToken || !holder.isConnected) return
    const start = Math.max(0, song.start || 0)
    this.ytReady = false
    this.yt = new YT.Player(holder.id, {
      host: "https://www.youtube-nocookie.com",
      width: "100%", height: "100%", videoId: song.youtubeId,
      playerVars: { start, end: start + 32, autoplay: 1, mute: 1, playsinline: 1, controls: 0, rel: 0, modestbranding: 1, iv_load_policy: 3, fs: 0, disablekb: 1 },
      events: {
        onReady: (e) => {
          if (token !== this.songToken) return
          this.ytReady = true
          if (this.muted) e.target.mute()
          else { e.target.unMute(); e.target.setVolume(100) }
          this.syncSong()
        },
        onStateChange: (e) => {
          if (token !== this.songToken) return
          if (e.data === YT.PlayerState?.ENDED || e.data === 0) this.next()
        },
        onError: (e) => {
          if (token !== this.songToken) return
          if (YT_ERRORS.includes(Number(e?.data))) this.songFailed()
        }
      }
    })
  }

  // Follows the viewer: plays while the status runs, pauses while it's held,
  // a sheet is open or the full text/caption is open.
  syncSong() {
    if (!this.yt || !this.ytReady) return
    try { this.paused ? this.yt.pauseVideo() : this.yt.playVideo() } catch (_) { /* player gone */ }
  }

  unmuteSong() {
    this.muted = false
    rememberSound(true)
    if (this.songChip) this.songChip.hidden = true
    this.element.dataset.sound = "on"
    if (!this.yt || !this.ytReady) return
    try {
      this.yt.unMute()
      this.yt.setVolume(100)
      this.yt.playVideo() // inside the tap: Android's WebView needs the gesture to start sound
    } catch (_) { /* player gone */ }
  }

  // Embedding blocked or the video gone: a link to YouTube instead.
  songFailed() {
    const song = this.status?.song
    this.stopSong()
    if (!this.songTileEl || !song) return
    const fallback = el("a", { class: "st-v-yt-fallback", href: song.url, target: "_blank", rel: "noopener noreferrer", "data-testid": "status-song-fallback",
                               onpointerdown: (e) => e.stopPropagation(), onpointerup: (e) => e.stopPropagation() }, [
      el("span", { class: "st-v-song-ico", text: "▶", "aria-hidden": "true" }),
      el("span", { class: "st-v-song-text" }, [
        el("small", { text: "Can't play here" }),
        el("strong", { text: song.title || "This song" }),
        el("span", { text: "Open on YouTube" })
      ])
    ])
    this.songTileEl.replaceWith(fallback)
    this.songTileEl = fallback
  }

  stopSong() {
    this.songToken = null
    this.ytReady = false
    if (this.yt) { try { this.yt.stopVideo?.(); this.yt.destroy?.() } catch (_) { /* already gone */ } }
    this.yt = null
  }

  songCard(song) {
    const label = song.service ? `Listen on ${song.service}` : "Listen"
    return el("a", {
      class: "st-v-song", href: song.url, target: "_blank", rel: "noopener noreferrer", "data-testid": "status-song",
      onpointerdown: (e) => e.stopPropagation(), onpointerup: (e) => e.stopPropagation()
    }, [
      el("span", { class: "st-v-song-ico", text: "♫", "aria-hidden": "true" }),
      el("span", { class: "st-v-song-text" }, [
        el("small", { text: "Now listening" }),
        el("strong", { text: song.title || "A song" }),
        song.artist ? el("span", { text: song.artist }) : null
      ]),
      el("span", { class: "st-v-song-go", text: label })
    ])
  }

  // ── Gestures ───────────────────────────────────────────────────────

  bindGestures(area) {
    area.addEventListener("pointerdown", (e) => {
      if (e.button > 0) return
      this.gesture = { x: e.clientX, y: e.clientY, held: false }
      area.setPointerCapture?.(e.pointerId)
      clearTimeout(this.holdTimer)
      this.holdTimer = setTimeout(() => { if (this.gesture) { this.gesture.held = true; this.pause("hold") } }, HOLD_MS)
    })
    area.addEventListener("pointermove", (e) => {
      if (!this.gesture || this.reduced) return
      const dy = e.clientY - this.gesture.y
      if (dy > 0 && Math.abs(dy) > Math.abs(e.clientX - this.gesture.x)) this.media.style.transform = `translateY(${Math.min(dy, 200) / 2}px)`
    })
    const end = (e, cancelled) => {
      clearTimeout(this.holdTimer)
      const g = this.gesture
      this.gesture = null
      this.media.style.transform = ""
      if (!g) return
      if (g.held) this.resume("hold")
      if (cancelled) return
      const dx = e.clientX - g.x
      const dy = e.clientY - g.y
      if (dy > SWIPE_DOWN && dy > Math.abs(dx)) return this.close()
      if (-dy > SWIPE_X && -dy > Math.abs(dx) && this.author.mine) return this.openViewers()
      if (Math.abs(dx) > SWIPE_X && Math.abs(dx) > Math.abs(dy)) return dx < 0 ? this.nextAuthor() : this.prevAuthor()
      if (g.held || Math.abs(dx) > 10 || Math.abs(dy) > 10) return
      const box = area.getBoundingClientRect()
      e.clientX - box.left < box.width * 0.33 ? this.prev() : this.next()
    }
    area.addEventListener("pointerup", (e) => end(e, false))
    area.addEventListener("pointercancel", (e) => end(e, true))
    area.addEventListener("contextmenu", (e) => e.preventDefault()) // long-press menus on phones
  }

  key(e) {
    if (e.target.closest?.("input, textarea")) return
    if (e.key === "ArrowRight") { e.preventDefault(); this.next() }
    else if (e.key === "ArrowLeft") { e.preventDefault(); this.prev() }
    else if (e.key === "Escape") {
      e.preventDefault()
      if (this.sheet && !this.sheet.hidden) this.closeSheet()
      else if (this.frameEl?.classList.contains("is-replying")) this.closeReply()
      else this.close()
    }
    else if (e.key === " ") { e.preventDefault(); this.reasons.has("key") ? this.resume("key") : this.pause("key") }
  }

  // ── Server ─────────────────────────────────────────────────────────

  post(path, body = {}) {
    return fetch(path, {
      method: "POST", keepalive: true, credentials: "same-origin",
      headers: { "Content-Type": "application/json", Accept: "application/json", "X-CSRF-Token": this.payload.csrf },
      body: JSON.stringify(body)
    })
  }

  markViewed(status) {
    markSeen([ status.id ]) // the feed strip greys the ring straight away (status_strip_controller)
    if (this.author.mine || this.viewed.has(status.id)) return
    this.viewed.add(status.id)
    status.seen = true
    this.post(`/statuses/${status.id}/view`).catch(() => {})
  }

  prefetch() {
    const upcoming = this.author.statuses[this.s + 1] || this.authors[this.a + 1]?.statuses.find(st => !st.seen) || this.authors[this.a + 1]?.statuses[0]
    if (upcoming?.image) { const img = new Image(); img.crossOrigin = "anonymous"; img.decoding = "async"; img.src = upcoming.image }
  }

  async react(reaction, button) {
    const status = this.status
    const before = status.myReaction
    status.myReaction = before === reaction.kind ? null : reaction.kind
    this.paintReactions(status)
    if (status.myReaction) this.burst(reaction.mark, button)
    try {
      const res = await this.post(`/statuses/${status.id}/react`, { kind: reaction.kind })
      const json = await res.json()
      if (!res.ok) throw new Error(json.error)
      status.myReaction = json.mine
      this.paintReactions(status)
    } catch (_) {
      status.myReaction = before
      this.paintReactions(status)
      this.say("Couldn't react. Check your connection.")
    }
  }

  paintReactions(status) {
    this.stageTarget.querySelectorAll(".st-v-react").forEach(b => {
      const on = b.dataset.kind === status.myReaction
      b.classList.toggle("is-on", on)
      b.setAttribute("aria-pressed", String(on))
    })
    this.paintHeart(status)
    this.paintPraying(status)
  }

  burst(mark, button) {
    if (this.reduced) return
    const box = button.getBoundingClientRect()
    const bit = el("span", { class: "st-v-burst", text: mark, "aria-hidden": "true" })
    bit.style.left = `${box.left + box.width / 2}px`
    bit.style.top = `${box.top}px`
    document.body.append(bit)
    setTimeout(() => bit.remove(), 900)
  }

  async reply(input) {
    const text = input.value.trim()
    if (!text) return
    input.disabled = true
    try {
      const res = await this.post(`/statuses/${this.status.id}/reply`, { body: text })
      const json = await res.json()
      if (!res.ok || !json.ok) throw new Error(json.error || "Couldn't send")
      input.value = ""
      this.syncSend(input)
      this.closeReply()
      this.say("Reply sent ✓")
    } catch (error) {
      this.say(error.message || "Couldn't send. Try again.")
    } finally {
      input.disabled = false
    }
  }

  say(message) {
    this.toast.textContent = message
    this.toast.classList.add("is-on")
    clearTimeout(this.toastTimer)
    this.toastTimer = setTimeout(() => this.toast.classList.remove("is-on"), 2600)
  }

  // ── Sheets: menu, viewers, report ──────────────────────────────────

  openSheet(title, children) {
    this.pause("sheet")
    this.sheet.replaceChildren(
      el("div", { class: "st-v-sheet-card" }, [
        el("div", { class: "st-v-sheet-head" }, [
          el("strong", { text: title }),
          el("button", { type: "button", class: "st-v-btn is-small", "aria-label": "Close", onclick: () => this.closeSheet() }, [ icon("close") ])
        ]),
        ...children
      ])
    )
    this.sheet.hidden = false
    this.sheet.onclick = (e) => { if (e.target === this.sheet) this.closeSheet() }
  }

  closeSheet() {
    this.sheet.hidden = true
    this.resume("sheet")
  }

  openMenu() {
    const author = this.author
    const status = this.status
    if (author.mine) {
      return this.openSheet("Your status", [
        el("button", { type: "button", class: "st-v-item", onclick: () => this.openViewers() }, [ icon("eye"), el("span", { text: `Seen by ${status.views || 0}` }) ]),
        el("button", { type: "button", class: "st-v-item", onclick: () => this.shareToWhatsApp() }, [ icon("share"), el("span", { text: "Share to WhatsApp Status" }) ]),
        el("a", { class: "st-v-item", href: "/statuses/new" }, [ icon("plus"), el("span", { text: "Add another status" }) ]),
        el("button", { type: "button", class: "st-v-item is-danger", "data-testid": "status-delete", onclick: () => this.confirmDelete() }, [ icon("trash"), el("span", { text: "Delete" }) ])
      ])
    }
    this.openSheet(author.name, [
      el("a", { class: "st-v-item", href: `/u/${encodeURIComponent(author.username)}` }, [ icon("user"), el("span", { text: "View profile" }) ]),
      el("button", { type: "button", class: "st-v-item", "data-testid": "status-mute", onclick: () => this.mute() }, [ icon("mute"), el("span", { text: `Mute ${author.name}'s status` }) ]),
      el("button", { type: "button", class: "st-v-item is-danger", "data-testid": "status-report", onclick: () => this.openReport() }, [ icon("flag"), el("span", { text: "Report" }) ])
    ])
  }

  confirmDelete() {
    this.openSheet("Delete this status?", [
      el("p", { class: "st-v-sheet-text", text: "It disappears for everyone straight away." }),
      el("button", { type: "button", class: "st-v-item is-danger", "data-testid": "status-delete-confirm", onclick: () => this.destroy() }, [ icon("trash"), el("span", { text: "Delete" }) ])
    ])
  }

  async destroy() {
    const status = this.status
    try {
      const res = await fetch(`/statuses/${status.id}`, {
        method: "DELETE", credentials: "same-origin",
        headers: { Accept: "application/json", "X-CSRF-Token": this.payload.csrf }
      })
      if (!res.ok) throw new Error()
      this.closeSheet()
      this.author.statuses.splice(this.s, 1)
      if (!this.author.statuses.length) {
        this.authors.splice(this.a, 1)
        if (!this.authors.length) return this.close()
        this.a = Math.min(this.a, this.authors.length - 1)
        this.s = 0
      } else {
        this.s = Math.min(this.s, this.author.statuses.length - 1)
      }
      this.render()
    } catch (_) {
      this.say("Couldn't delete. Try again.")
    }
  }

  // Insights on your own status: views, reactions, replies and reshares,
  // when it disappears, then who saw it and what they did. Keep it as a
  // breath, share it, or delete it from here.
  async openViewers() {
    const status = this.status
    const tiles = el("div", { class: "st-v-stats", "data-testid": "status-insights" })
    const tip = el("p", { class: "st-v-expiry", hidden: true })
    const list = el("ul", { class: "st-v-people" }, [ el("li", { class: "st-v-dim", text: "Loading…" }) ])
    const keep = status.kind !== "shared" && status.body
      ? el("a", { class: "st-v-act is-main", href: `/posts/new?prefill=${encodeURIComponent(status.body)}`, "data-turbo": "true", "data-testid": "status-post-as-breath" },
               [ icon("plus"), el("span", { text: "Post as breath" }) ])
      : null
    const acts = el("div", { class: "st-v-acts" }, [
      keep,
      el("button", { type: "button", class: "st-v-act", onclick: () => this.shareToWhatsApp() }, [ icon("share"), el("span", { text: "Share" }) ]),
      el("button", { type: "button", class: "st-v-act is-danger", onclick: () => this.confirmDelete() }, [ icon("trash"), el("span", { text: "Delete" }) ])
    ])
    this.openSheet(`Viewed by ${status.views || 0}`, [ tiles, tip, list, acts ])
    try {
      const res = await fetch(`/statuses/${status.id}/viewers`, { headers: { Accept: "application/json" }, credentials: "same-origin" })
      const json = await res.json()
      const st = json.stats || { views: json.count }
      const tile = (n, label, hi) => el("div", { class: `st-v-stat${hi ? " is-hi" : ""}` }, [ el("strong", { text: String(n || 0) }), el("span", { text: label }) ])
      tiles.replaceChildren(
        tile(st.views, st.views === 1 ? "View" : "Views", true),
        tile(st.reactions, st.reactions === 1 ? "Reaction" : "Reactions"),
        tile(st.replies, st.replies === 1 ? "Reply" : "Replies"),
        tile(st.reshares, st.reshares === 1 ? "Reshare" : "Reshares")
      )
      if (json.expires) { tip.textContent = `⏳ ${json.expires}.${keep ? " Post it as a breath to keep it on your profile." : ""}`; tip.hidden = false }
      list.replaceChildren(...(json.people.length ? json.people.map(p => el("li", { class: "st-v-person" }, [
        avatar(p, 38),
        el("span", { class: "st-v-person-text" }, [ el("span", { class: "st-v-person-name", text: p.name }), el("span", { class: "st-v-dim", text: p.at }) ]),
        p.replied ? el("span", { class: "st-v-tag", text: "Replied" }) : null,
        p.reshared ? el("span", { class: "st-v-tag", text: "Reshared" }) : null,
        p.reaction ? el("span", { class: "st-v-person-react", text: p.reaction }) : null
      ])) : [ el("li", { class: "st-v-dim", text: "No views yet." }) ]))
    } catch (_) {
      list.replaceChildren(el("li", { class: "st-v-dim", text: "Couldn't load. Try again." }))
    }
  }

  async mute() {
    const author = this.author
    try {
      const res = await fetch(`/statuses/mutes?user_id=${author.id}`, {
        method: "POST", credentials: "same-origin",
        headers: { Accept: "application/json", "X-CSRF-Token": this.payload.csrf }
      })
      if (!res.ok) throw new Error()
      this.closeSheet()
      this.say(`Muted. Unmute any time in Status privacy.`)
      setTimeout(() => this.nextAuthor(), 900)
    } catch (_) {
      this.say("Couldn't mute. Try again.")
    }
  }

  openReport() {
    const choices = REPORT_REASONS.map(reason => el("button", {
      type: "button", class: "st-v-item", onclick: () => this.report(reason)
    }, [ el("span", { text: reason }) ]))
    this.openSheet("Why are you reporting this?", [
      el("p", { class: "st-v-sheet-text", text: "A moderator will look at it. They won't know it was you." }), ...choices
    ])
  }

  async report(reason) {
    try {
      const res = await this.post(`/statuses/${this.status.id}/report`, { reason })
      if (!res.ok) throw new Error()
      this.closeSheet()
      this.say("Thanks. A moderator will review it.")
    } catch (_) {
      this.say("Couldn't send the report. Try again.")
    }
  }

  // ── Share to WhatsApp Status ───────────────────────────────────────

  async shareToWhatsApp() {
    this.pause("share")
    this.say("Making your image…")
    try {
      const { renderStatusCard } = await import("../share/status_card")
      const canvas = await renderStatusCard(this.status, this.author, this.payload)
      const text = `Join me on Brethreign: ${this.payload.shareBase}`
      const native = window.BrethreignNative
      if (typeof native?.shareImage === "function") {
        native.shareImage(canvas.toDataURL("image/png"), text)
        this.say("Pick WhatsApp, then My status.")
        return
      }
      const blob = await new Promise(resolve => canvas.toBlob(resolve, "image/png"))
      const file = new File([ blob ], "brethreign-status.png", { type: "image/png" })
      if (navigator.canShare?.({ files: [ file ] })) {
        try { await navigator.share({ files: [ file ], text }) } catch (error) { if (error?.name !== "AbortError") throw error }
        return
      }
      if (/Hotwire Native|Turbo Native/.test(navigator.userAgent)) {
        this.say("Update the Brethreign app to share images.")
        return
      }
      const url = URL.createObjectURL(blob)
      const a = el("a", { href: url, download: "brethreign-status.png" })
      document.body.append(a)
      a.click()
      a.remove()
      setTimeout(() => URL.revokeObjectURL(url), 4000)
      this.say("Saved. Post it to your WhatsApp Status.")
    } catch (_) {
      this.say("Couldn't make the image. Try again.")
    } finally {
      this.element.dataset.shared = "1"
      this.resume("share")
    }
  }
}

// ── Small DOM helpers (all user text goes in as textContent) ─────────

function el(tag, attrs = {}, children = []) {
  const node = document.createElement(tag)
  for (const [ key, value ] of Object.entries(attrs)) {
    if (value === null || value === undefined || value === false) continue
    if (key === "text") node.textContent = value
    else if (key.startsWith("on") && typeof value === "function") node[key] = value
    else if (key === "hidden") node.hidden = !!value
    else node.setAttribute(key, value === true ? "" : value)
  }
  children.filter(Boolean).forEach(child => node.append(child))
  return node
}

function avatar(person, size) {
  if (person.avatar) {
    const img = el("img", { class: "st-v-av", src: person.avatar, alt: "", width: size, height: size })
    return img
  }
  const span = el("span", { class: "st-v-av is-initial", text: person.initial || "?", "aria-hidden": "true" })
  if (person.tint) span.setAttribute("style", person.tint)
  span.style.width = span.style.height = `${size}px`
  return span
}

function sizeFor(text = "") {
  const n = (text || "").length
  return n > 450 ? "xxs" : n > 300 ? "xs" : n > 180 ? "s" : n > 90 ? "m" : "l"
}

// 5 seconds, plus about a second for every 25 words, up to 15 seconds.
function readingTime(text = "") {
  const words = (text || "").trim().split(/\s+/).filter(Boolean).length
  return Math.min(15000, 5000 + Math.round((words / 25) * 1000))
}

const PATHS = {
  close: "M6 6l12 12M18 6L6 18",
  back: "M19 12H5m6-6l-6 6 6 6",
  more: "M12 5h.01M12 12h.01M12 19h.01",
  send: "M4 12l16-8-6 16-2.5-6.5z",
  eye: "M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12zm10 3a3 3 0 1 0 0-6 3 3 0 0 0 0 6z",
  share: "M12 3v12M7 8l5-5 5 5M5 14v6h14v-6",
  trash: "M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13",
  flag: "M5 21V4m0 0h11l-2 4 2 4H5",
  mute: "M4 9v6h4l5 4V5L8 9H4zm12 0l5 6m0-6l-5 6",
  user: "M12 12a4 4 0 1 0 0-8 4 4 0 0 0 0 8zm-7 9a7 7 0 0 1 14 0",
  plus: "M12 5v14M5 12h14",
  soundOn: "M4 9v6h4l5 4V5L8 9H4zm12.5-1.5a6 6 0 0 1 0 9M19 5a9.5 9.5 0 0 1 0 14",
  soundOff: "M4 9v6h4l5 4V5L8 9H4zm12 0l5 6m0-6l-5 6",
  heart: "M12 20s-7.5-4.6-9.2-9.4C1.6 7.2 3.8 4 7.1 4c2 0 3.6 1.1 4.9 2.9C13.3 5.1 14.9 4 16.9 4c3.3 0 5.5 3.2 4.3 6.6C19.5 15.4 12 20 12 20z",
  smile: "M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM8.5 14.5s1.3 2 3.5 2 3.5-2 3.5-2M9 9.5h.01M15 9.5h.01",
  reshare: "M17 2l4 4-4 4M3 11V9a3 3 0 0 1 3-3h15M7 22l-4-4 4-4M21 13v2a3 3 0 0 1-3 3H3",
  up: "M6 15l6-6 6 6",
  book: "M4 5a2 2 0 0 1 2-2h13v16H6a2 2 0 0 0-2 2zM4 19V5M8 7h7",
  chat: "M4 5h16v11H9l-5 4z"
}

function icon(name) {
  const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg")
  svg.setAttribute("viewBox", "0 0 24 24")
  svg.setAttribute("aria-hidden", "true")
  const path = document.createElementNS("http://www.w3.org/2000/svg", "path")
  path.setAttribute("d", PATHS[name])
  path.setAttribute("fill", "none")
  path.setAttribute("stroke", "currentColor")
  path.setAttribute("stroke-width", name === "more" ? "3.4" : "2.2")
  path.setAttribute("stroke-linecap", "round")
  path.setAttribute("stroke-linejoin", "round")
  svg.append(path)
  return svg
}
