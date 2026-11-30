// "Brethreign today": a short vertical trailer (1080x1920) of the day's best,
// made in the admin's browser and shared to WhatsApp, Instagram, TikTok, X and
// LinkedIn. Each slide is drawn once; every frame only composites them, with a
// gentle rise-and-fade between slides and a slow push-in while one is shown.
import { renderCard, loadAssets, loadImage, THEMES, STACK, drawLockup, lockupWidth, drawQR, fitText, drawLines, roundRect, hexToRgba } from "./card_renderer"
import { encodeScene, W, H, FPS } from "./thread_video"

const INTRO = 2.4
const PER = 3.2
const OUTRO = 3.4
const FADE = 0.55
const GREEN = "#0e5c43"
const MINT = "#3cdb9d"
const GOLD = "#e9b44c"
const SERIF = `"Playfair Display", Georgia, "Times New Roman", serif`

const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v))
const easeOut = (t) => 1 - Math.pow(1 - t, 3)

export function trailerLength(count) { return INTRO + count * PER + OUTRO }

function blank() {
  const c = document.createElement("canvas")
  c.width = W
  c.height = H
  return c
}

class TrailerScene {
  constructor(data, slides, { theme, assets }) {
    this.data = data
    this.theme = theme === "dark" ? "dark" : "light"
    this.T = THEMES[this.theme]
    this.accent = this.theme === "dark" ? MINT : GREEN
    this.background = this.paintBackground()
    this.intro = this.paintIntro()
    this.outro = this.paintOutro()
    this.slides = slides.map(s => this.paintSlide(s, assets))
    this.duration = trailerLength(this.slides.length)
    this.canvas = blank()
    this.ctx = this.canvas.getContext("2d")
  }

  // ── Painting each slide once ──

  paintBackground() {
    const c = blank()
    const ctx = c.getContext("2d")
    const g = ctx.createLinearGradient(0, 0, W, H)
    g.addColorStop(0, this.T.frame[0])
    g.addColorStop(1, this.T.frame[1])
    ctx.fillStyle = g
    ctx.fillRect(0, 0, W, H)
    const glow = ctx.createRadialGradient(W * 0.8, H * 0.18, 0, W * 0.8, H * 0.18, W * 0.9)
    glow.addColorStop(0, hexToRgba(MINT, this.T.glow))
    glow.addColorStop(1, hexToRgba(MINT, 0))
    ctx.fillStyle = glow
    ctx.fillRect(0, 0, W, H)
    return c
  }

  chip(ctx, text, y, { fill = hexToRgba(this.accent, 0.14), color = this.accent } = {}) {
    ctx.font = `700 34px ${STACK}`
    const w = ctx.measureText(text.toUpperCase()).width + 64
    const x = (W - w) / 2
    ctx.fillStyle = fill
    roundRect(ctx, x, y, w, 72, 36)
    ctx.fill()
    ctx.fillStyle = color
    ctx.textAlign = "center"
    ctx.textBaseline = "middle"
    ctx.fillText(text.toUpperCase(), W / 2, y + 37)
  }

  paintIntro() {
    const c = blank()
    const ctx = c.getContext("2d")
    ctx.fillStyle = "#0b2a1e"
    ctx.fillRect(0, 0, W, H)
    const glow = ctx.createRadialGradient(W / 2, H * 0.46, 0, W / 2, H * 0.46, W)
    glow.addColorStop(0, hexToRgba(MINT, 0.35))
    glow.addColorStop(1, hexToRgba(MINT, 0))
    ctx.fillStyle = glow
    ctx.fillRect(0, 0, W, H)
    const lh = 120
    drawLockup(ctx, (W - lockupWidth(lh)) / 2, H * 0.36, lh, MINT, "#f5f1e6")
    ctx.textAlign = "center"
    ctx.textBaseline = "alphabetic"
    ctx.fillStyle = "#f5f1e6"
    ctx.font = `700 92px ${SERIF}`
    ctx.fillText("Today on", W / 2, H * 0.56)
    ctx.fillText("Brethreign", W / 2, H * 0.56 + 104)
    ctx.fillStyle = GOLD
    ctx.font = `600 44px ${STACK}`
    ctx.fillText(this.data.date_label || "", W / 2, H * 0.56 + 200)
    return c
  }

  paintOutro() {
    const c = blank()
    const ctx = c.getContext("2d")
    ctx.fillStyle = "#0b2a1e"
    ctx.fillRect(0, 0, W, H)
    const lh = 96
    drawLockup(ctx, (W - lockupWidth(lh)) / 2, 300, lh, MINT, "#f5f1e6")
    ctx.textAlign = "center"
    ctx.textBaseline = "alphabetic"
    ctx.fillStyle = "#f5f1e6"
    ctx.font = `700 84px ${SERIF}`
    ctx.fillText("Join the", W / 2, 620)
    ctx.fillText("conversation", W / 2, 716)
    ctx.font = `500 40px ${STACK}`
    ctx.fillStyle = "rgba(245, 241, 230, 0.82)"
    ctx.fillText("Faith, work and life, talked about kindly.", W / 2, 800)
    if (this.data.qr) {
      const size = 420
      const x = (W - size) / 2
      ctx.fillStyle = "#ffffff"
      roundRect(ctx, x - 36, 900, size + 72, size + 72, 36)
      ctx.fill()
      drawQR(ctx, this.data.qr, x, 936, size, "#0f1a16")
    }
    ctx.fillStyle = MINT
    ctx.font = `800 68px ${STACK}`
    ctx.fillText(this.data.link_label || "brethreign.com", W / 2, 1520)
    ctx.fillStyle = "rgba(245, 241, 230, 0.75)"
    ctx.font = `500 38px ${STACK}`
    ctx.fillText("Free on iPhone and the web · Android soon", W / 2, 1590)
    return c
  }

  paintSlide(slide, assets) {
    const c = blank()
    const ctx = c.getContext("2d")
    if (slide.type === "verse") this.paintVerse(ctx, slide.data)
    else if (slide.type === "breath") this.paintBreath(ctx, slide.data, assets[slide.id])
    else if (slide.type === "screen") this.paintScreen(ctx, slide.data, assets[slide.id])
    else if (slide.type === "piece") this.paintPiece(ctx, slide.data)
    else if (slide.type === "stats") this.paintStats(ctx, slide.data)
    return c
  }

  paintVerse(ctx, d) {
    this.chip(ctx, "Verse of the day", 330)
    const text = `“${d.text}”`
    const fit = fitText(ctx, text, { sizes: [86, 78, 70, 62, 56, 50], weight: 400, maxWidth: W - 200, maxHeight: 900, lineHeight: 1.3, base: { italic: true } })
    const top = 520 + Math.max(0, (900 - fit.height) / 2)
    drawLines(ctx, fit.lines, 100, top, { size: fit.size, lh: fit.lh, color: this.T.ink })
    ctx.textAlign = "left"
    ctx.fillStyle = this.accent
    ctx.font = `700 46px ${STACK}`
    ctx.fillText(d.reference || "", 100, top + fit.height + 90)
  }

  paintBreath(ctx, d, card) {
    if (!card) { this.chip(ctx, "From the community", 150); return }
    const scale = Math.min(1, (H - 420) / card.height)
    const w = card.width * scale
    const h = card.height * scale
    const top = 260 + Math.max(0, (H - 420 - h) / 2)
    // The label sits just above the card, whatever its height.
    this.chip(ctx, "From the community", Math.max(110, top - 30))
    ctx.drawImage(card, (W - w) / 2, top + 40, w, h)
  }

  paintScreen(ctx, d, poster) {
    this.chip(ctx, "Watch this", 160, { fill: "rgba(29, 26, 20, 0.9)", color: GOLD })
    const pw = 520, ph = 780, px = (W - pw) / 2, py = 290
    ctx.save()
    ctx.shadowColor = this.T.shadow
    ctx.shadowBlur = 60
    ctx.shadowOffsetY = 24
    roundRect(ctx, px, py, pw, ph, 28)
    ctx.fillStyle = "#1d1a14"
    ctx.fill()
    ctx.restore()
    ctx.save()
    roundRect(ctx, px, py, pw, ph, 28)
    ctx.clip()
    if (poster) ctx.drawImage(poster, px, py, pw, ph)
    ctx.restore()
    ctx.textAlign = "center"
    ctx.textBaseline = "alphabetic"
    ctx.fillStyle = this.T.ink
    const title = fitText(ctx, d.title || "", { sizes: [76, 66, 58, 50], weight: 800, maxWidth: W - 160, maxHeight: 190, lineHeight: 1.12 })
    let y = py + ph + 70
    title.lines.forEach((line, i) => {
      ctx.font = `800 ${title.size}px ${STACK}`
      ctx.fillText(line.pieces.map(p => p.text).join(""), W / 2, y + i * title.lh + title.size * 0.36)
    })
    y += title.height + 40
    ctx.fillStyle = this.T.muted
    ctx.font = `500 38px ${STACK}`
    if (d.meta) { ctx.fillText(d.meta, W / 2, y); y += 56 }
    if (d.where) { ctx.fillStyle = this.T.ink; ctx.font = `700 40px ${STACK}`; ctx.fillText(`Watch on ${d.where}`, W / 2, y); y += 56 }
    if (d.think) {
      const box = fitText(ctx, d.think, { sizes: [36, 33, 30], weight: 400, maxWidth: W - 260, maxHeight: 170, lineHeight: 1.35 })
      const bh = box.height + 110
      ctx.fillStyle = hexToRgba(this.accent, 0.12)
      roundRect(ctx, 100, y + 10, W - 200, bh, 28)
      ctx.fill()
      ctx.fillStyle = this.accent
      ctx.font = `700 28px ${STACK}`
      ctx.textAlign = "left"
      ctx.fillText("THINK ABOUT", 130, y + 62)
      drawLines(ctx, box.lines, 130, y + 80, { size: box.size, lh: box.lh, color: this.T.soft })
    }
  }

  paintPiece(ctx, d) {
    this.chip(ctx, d.label || "Updates", 330)
    ctx.textAlign = "left"
    ctx.fillStyle = this.T.muted
    ctx.font = `600 40px ${STACK}`
    ctx.fillText(d.source ? `via ${d.source}` : "", 100, 530)
    const title = fitText(ctx, d.title || "", { sizes: [80, 72, 64, 58, 52], weight: 800, maxWidth: W - 200, maxHeight: 520, lineHeight: 1.15 })
    drawLines(ctx, title.lines, 100, 580, { size: title.size, weight: 800, lh: title.lh, color: this.T.ink })
    if (d.summary) {
      const s = fitText(ctx, d.summary, { sizes: [44, 40, 36], weight: 400, maxWidth: W - 200, maxHeight: 520, lineHeight: 1.45 })
      drawLines(ctx, s.lines, 100, 640 + title.height, { size: s.size, lh: s.lh, color: this.T.soft })
    }
    ctx.fillStyle = this.accent
    ctx.font = `700 42px ${STACK}`
    ctx.fillText("Read and discuss it on Brethreign →", 100, H - 300)
  }

  paintStats(ctx, d) {
    this.chip(ctx, "Today on Brethreign", 380)
    ctx.textAlign = "center"
    ctx.textBaseline = "alphabetic"
    const lines = d.lines || []
    lines.forEach((line, i) => {
      const y = 700 + i * 300
      ctx.fillStyle = this.accent
      ctx.font = `800 150px ${STACK}`
      ctx.fillText(line.number, W / 2, y)
      ctx.fillStyle = this.T.soft
      ctx.font = `600 52px ${STACK}`
      ctx.fillText(line.words, W / 2, y + 76)
    })
  }

  // ── Each frame ──

  draw(t) {
    const ctx = this.ctx
    ctx.globalAlpha = 1
    ctx.drawImage(this.background, 0, 0)
    const slideStart = INTRO
    const outroAt = INTRO + this.slides.length * PER
    if (t < slideStart) {
      this.layer(this.intro, 1, 0, 1 + 0.03 * (t / INTRO))
      if (t > slideStart - FADE && this.slides[0]) this.enter(this.slides[0], (t - (slideStart - FADE)) / FADE)
      return
    }
    if (t >= outroAt - FADE) {
      const p = clamp((t - (outroAt - FADE)) / FADE)
      const last = this.slides[this.slides.length - 1]
      if (last && p < 1) this.layer(last, 1 - p, -60 * p, 1.03)
      this.layer(this.outro, easeOut(p), 80 * (1 - easeOut(p)), 1)
      this.dots(this.slides.length)
      return
    }
    const i = Math.min(this.slides.length - 1, Math.floor((t - slideStart) / PER))
    const local = t - slideStart - i * PER
    const push = 1 + 0.03 * (local / PER)
    if (local < FADE && i > 0) {
      const p = local / FADE
      this.layer(this.slides[i - 1], 1 - p, -60 * p, 1.03)
      this.enter(this.slides[i], p)
    } else {
      this.layer(this.slides[i], 1, 0, push)
    }
    this.dots(i)
  }

  enter(slide, p) {
    const e = easeOut(clamp(p))
    this.layer(slide, e, 90 * (1 - e), 1)
  }

  layer(canvas, alpha, dy, scale) {
    const ctx = this.ctx
    ctx.save()
    ctx.globalAlpha = clamp(alpha)
    ctx.translate(W / 2, H / 2 + dy)
    ctx.scale(scale, scale)
    ctx.drawImage(canvas, -W / 2, -H / 2)
    ctx.restore()
  }

  dots(active) {
    const ctx = this.ctx
    const n = this.slides.length
    const size = 14, gap = 14
    const total = n * size + (n - 1) * gap
    let x = (W - total) / 2
    for (let i = 0; i < n; i++) {
      ctx.globalAlpha = 1
      ctx.fillStyle = i === active ? this.accent : this.T.line
      roundRect(ctx, x, H - 110, size, size, 7)
      ctx.fill()
      x += size + gap
    }
    ctx.textAlign = "center"
    ctx.textBaseline = "alphabetic"
    ctx.fillStyle = this.T.muted
    ctx.font = `600 32px ${STACK}`
    ctx.fillText("brethreign.com", W / 2, H - 140)
  }

  release() {
    for (const c of [this.canvas, this.background, this.intro, this.outro, ...this.slides]) {
      if (c) { c.width = 0; c.height = 0 }
    }
    this.slides = []
  }
}

// Loads what the slides need: breath cards (with their avatars and photos) and posters.
async function prepare(slides, theme) {
  if (document.fonts?.load) {
    await Promise.all([`700 92px ${SERIF}`, `800 80px ${STACK}`, `600 40px ${STACK}`].map(f => document.fonts.load(f).catch(() => null)))
  }
  const assets = {}
  for (const slide of slides) {
    if (slide.type === "breath") {
      const cardAssets = await loadAssets(slide.data.card)
      assets[slide.id] = renderCard(slide.data.card, { format: "story", theme, assets: cardAssets, total: 1, index: 1, bare: true })
    } else if (slide.type === "screen" && slide.data.poster) {
      assets[slide.id] = await loadImage(slide.data.poster).catch(() => null)
    }
  }
  return assets
}

// data: { date_label, link_label, qr }, slides: the chosen slides in order.
// options: { theme, onProgress(0..1), signal }. Returns { blob, type, ext, duration }.
export async function makeTodayTrailer(data, slides, options = {}) {
  const assets = await prepare(slides, options.theme)
  return encodeScene(new TrailerScene(data, slides, { theme: options.theme, assets }), options)
}

