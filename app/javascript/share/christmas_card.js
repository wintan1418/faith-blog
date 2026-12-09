// Christmas 2026 on Brethreign: today's day as a picture for Status, stories
// and feeds: the gift (or the carol), the verse, the song of the day and a
// QR code that opens /christmas (with the sharer's invite). Story (1080x1920)
// or Square (1080x1080), light or dark; shared through the same sheet as the
// Advent and celebration cards (share/celebration_card.js), which hands the
// picture to the Android app's share bridge, the phone's share sheet, or a
// download on the web. Loaded on demand. Remove after the season.

import { FORMATS, STACK, THEMES, fitText, drawLines, roundRect, drawLockup, drawQR, hexToRgba } from "./card_renderer"
import { CardSheet } from "./celebration_card"

const SERIF = `Fraunces, "Fraunces", Georgia, "Times New Roman", serif`
const RED = "#b3122e"
const GOLD = "#d4af59"
const EVERGREEN = "#0b2a1e"
const PINE = "#0d6a4b"
const CARD_FORMATS = { story: FORMATS.story, square: FORMATS.square }

function centered(ctx, text, cx, y, font, color) {
  ctx.font = font
  ctx.fillStyle = color
  ctx.textAlign = "center"
  ctx.textBaseline = "alphabetic"
  ctx.fillText(text, cx, y)
}

function snow(ctx, x, y, w, h, count, maxR, seedBase) {
  let seed = seedBase
  const rand = () => { seed = (seed * 9301 + 49297) % 233280; return seed / 233280 }
  ctx.fillStyle = "#fffdf7"
  for (let i = 0; i < count; i++) {
    ctx.globalAlpha = 0.22 + rand() * 0.6
    ctx.beginPath()
    ctx.arc(x + rand() * w, y + rand() * h, 1.4 + rand() * maxR, 0, Math.PI * 2)
    ctx.fill()
  }
  ctx.globalAlpha = 1
}

// The evergreen band: snow, a warm glow and a wrapped gift with the day
// number (the 12 Days) or a gold music note (carols on the way).
function drawBand(ctx, data, x, y, w, h, r, story) {
  ctx.save()
  roundRect(ctx, x, y, w, h, r)
  ctx.clip()
  const g = ctx.createLinearGradient(x, y, x, y + h)
  g.addColorStop(0, "#134a35")
  g.addColorStop(1, EVERGREEN)
  ctx.fillStyle = g
  ctx.fillRect(x, y, w, h)
  const glow = ctx.createRadialGradient(x + w / 2, y + h * 0.58, 0, x + w / 2, y + h * 0.58, w * 0.6)
  glow.addColorStop(0, "rgba(233,180,76,0.32)")
  glow.addColorStop(1, "rgba(233,180,76,0)")
  ctx.fillStyle = glow
  ctx.fillRect(x, y, w, h)
  snow(ctx, x, y, w, h, story ? 80 : 50, story ? 4.5 : 3.4, 7 + Number(data.number || data.dayOfMonth || 1))
  ctx.restore()

  // Kicker over the art.
  ctx.save()
  if ("letterSpacing" in ctx) ctx.letterSpacing = `${story ? 6 : 4}px`
  centered(ctx, String(data.bandKicker || "").toUpperCase(), x + w / 2, y + (story ? 72 : 46), `700 ${story ? 26 : 18}px ${STACK}`, GOLD)
  ctx.restore()

  const cx = x + w / 2
  const size = h * (story ? 0.5 : 0.52)
  const by = y + h * 0.56 - size / 2 + (story ? 20 : 10)
  if (data.twelve) {
    // A wrapped gift: red box, gold ribbon and bow, the day number on it.
    const bw = size * 1.06, bh = size * 0.82, bx = cx - bw / 2, top = by + size * 0.2
    ctx.save()
    ctx.shadowColor = "rgba(0,0,0,0.45)"
    ctx.shadowBlur = 40
    ctx.shadowOffsetY = 16
    ctx.fillStyle = RED
    roundRect(ctx, bx, top, bw, bh, bw * 0.08)
    ctx.fill()
    ctx.restore()
    ctx.fillStyle = "#8f0f26"
    roundRect(ctx, bx - bw * 0.04, top - bh * 0.02, bw * 1.08, bh * 0.2, bw * 0.05)
    ctx.fill()
    ctx.fillStyle = GOLD
    ctx.fillRect(cx - bw * 0.06, top - bh * 0.02, bw * 0.12, bh * 1.02)
    // Bow.
    ctx.beginPath()
    ctx.ellipse(cx - bw * 0.16, top - bh * 0.1, bw * 0.16, bh * 0.1, -0.4, 0, Math.PI * 2)
    ctx.ellipse(cx + bw * 0.16, top - bh * 0.1, bw * 0.16, bh * 0.1, 0.4, 0, Math.PI * 2)
    ctx.fill()
    ctx.beginPath()
    ctx.arc(cx, top - bh * 0.05, bw * 0.06, 0, Math.PI * 2)
    ctx.fillStyle = "#e9c46a"
    ctx.fill()
    // The number sits on a cream tag so it reads over the ribbon.
    const tagR = bh * 0.3
    ctx.save()
    ctx.shadowColor = "rgba(0,0,0,0.3)"
    ctx.shadowBlur = 16
    ctx.beginPath()
    ctx.arc(cx, top + bh * 0.58, tagR, 0, Math.PI * 2)
    ctx.fillStyle = "#fffaf0"
    ctx.fill()
    ctx.restore()
    const label = data.christmas ? "★" : String(data.number)
    centered(ctx, label, cx, top + bh * 0.58 + tagR * 0.38, `800 ${Math.round(tagR * 1.05)}px ${SERIF}`, RED)
  } else {
    // Carols on the way: a gold quaver.
    ctx.save()
    ctx.fillStyle = GOLD
    ctx.shadowColor = "rgba(0,0,0,0.35)"
    ctx.shadowBlur = 30
    const nx = cx - size * 0.12, ny = by + size * 0.78
    ctx.beginPath()
    ctx.ellipse(nx - size * 0.12, ny, size * 0.17, size * 0.12, -0.45, 0, Math.PI * 2)
    ctx.ellipse(nx + size * 0.34, ny - size * 0.12, size * 0.17, size * 0.12, -0.45, 0, Math.PI * 2)
    ctx.fill()
    ctx.fillRect(nx + size * 0.02, by + size * 0.04, size * 0.06, ny - by - size * 0.04)
    ctx.fillRect(nx + size * 0.48, by - size * 0.08, size * 0.06, ny - by - size * 0.04)
    ctx.beginPath()
    ctx.moveTo(nx + size * 0.02, by + size * 0.04)
    ctx.lineTo(nx + size * 0.54, by - size * 0.08)
    ctx.lineTo(nx + size * 0.54, by + size * 0.08)
    ctx.lineTo(nx + size * 0.02, by + size * 0.2)
    ctx.closePath()
    ctx.fill()
    ctx.restore()
  }

  // Lights along the bottom edge.
  const colors = [RED, GOLD, "#3cdb9d"]
  for (let sx = x + 26, i = 0; sx < x + w - 20; sx += story ? 52 : 38, i++) {
    ctx.beginPath()
    ctx.arc(sx, y + h - (story ? 22 : 15), story ? 8 : 6, 0, Math.PI * 2)
    ctx.fillStyle = colors[i % 3]
    ctx.fill()
  }
}

// data: { twelve, christmas, number, dayOfMonth, bandKicker, lead, headline,
//         verse, reference, song, username, qr }
export function renderChristmasCard(data, { format = "story", theme = "light" } = {}) {
  const f = CARD_FORMATS[format] || CARD_FORMATS.story
  const t = THEMES[theme] || THEMES.light
  const story = format === "story"
  const canvas = document.createElement("canvas")
  canvas.width = f.width
  canvas.height = f.height
  const ctx = canvas.getContext("2d")
  const W = f.width, H = f.height
  const accentInk = theme === "dark" ? "#ff8a9a" : RED
  const goldInk = theme === "dark" ? GOLD : "#9a6b12"

  const frame = ctx.createLinearGradient(0, 0, 0, H)
  frame.addColorStop(0, t.frame[0])
  frame.addColorStop(1, t.frame[1])
  ctx.fillStyle = frame
  ctx.fillRect(0, 0, W, H)
  const wash = ctx.createRadialGradient(W * 0.5, 0, 0, W * 0.5, 0, H * 0.8)
  wash.addColorStop(0, hexToRgba(RED, t.glow * 0.6))
  wash.addColorStop(1, hexToRgba(RED, 0))
  ctx.fillStyle = wash
  ctx.fillRect(0, 0, W, H)

  const m = story ? 64 : 40
  const pad = story ? 72 : 48
  const r = story ? 48 : 36
  const cardX = m, cardY = m, cardW = W - m * 2, cardH = H - m * 2
  ctx.save()
  ctx.shadowColor = t.shadow
  ctx.shadowBlur = 60
  ctx.shadowOffsetY = 18
  ctx.fillStyle = t.card
  roundRect(ctx, cardX, cardY, cardW, cardH, r)
  ctx.fill()
  ctx.restore()

  const innerW = cardW - pad * 2
  const cx = W / 2
  const bandH = story ? 600 : 290
  drawBand(ctx, data, cardX + 16, cardY + 16, cardW - 32, bandH, r - 12, story)

  // Foot: logo + address, QR to /christmas.
  const qrSize = story ? 196 : 124
  const footY = cardY + cardH - pad - qrSize
  const lockH = story ? 58 : 38
  drawLockup(ctx, cardX + pad, footY + (qrSize - lockH) / 2 - (story ? 22 : 14), lockH, theme === "dark" ? "#3cdb9d" : PINE, t.ink)
  ctx.font = `600 ${story ? 29 : 20}px ${STACK}`
  ctx.fillStyle = t.muted
  ctx.textAlign = "left"
  ctx.textBaseline = "alphabetic"
  ctx.fillText("Listen to today's song free", cardX + pad + 2, footY + (qrSize + lockH) / 2 + (story ? 22 : 14))
  ctx.font = `700 ${story ? 29 : 20}px ${STACK}`
  ctx.fillStyle = accentInk
  ctx.fillText("brethreign.com/christmas", cardX + pad + 2, footY + (qrSize + lockH) / 2 + (story ? 62 : 40))
  if (data.qr?.length) drawQR(ctx, data.qr, cardX + cardW - pad - qrSize, footY, qrSize, "#14201b")
  ctx.strokeStyle = t.line
  ctx.lineWidth = 2
  const ruleY = footY - (story ? 44 : 24)
  ctx.beginPath(); ctx.moveTo(cardX + pad, ruleY); ctx.lineTo(cardX + cardW - pad, ruleY); ctx.stroke()

  // Body: the lead line, the gift, the verse, the song and the sharer.
  const top = cardY + 16 + bandH + (story ? 50 : 24)
  const bottom = ruleY - (story ? 36 : 18)
  const blocks = []

  if (data.lead) {
    const leadSize = story ? 34 : 22
    ctx.font = `italic 500 ${leadSize}px ${SERIF}`
    const leadFit = fitText(ctx, data.lead, { sizes: story ? [34, 31, 28] : [22, 20, 18], weight: 500, maxWidth: innerW, maxHeight: leadSize * 3, lineHeight: 1.3, base: { italic: true } })
    blocks.push({ h: leadFit.height + (story ? 10 : 4), draw: (y) => {
      leadFit.lines.forEach((line, i) => drawLines(ctx, [{ ...line, gapBefore: false }], cx - line.width / 2, y + i * leadFit.lh, { size: leadFit.size, weight: 500, lh: leadFit.lh, color: t.soft }))
    } })
  }

  // The gift itself, big: plain-text wrap in the serif face.
  let headSize = story ? (data.twelve ? 96 : 66) : (data.twelve ? 54 : 38)
  let headLines = []
  for (let attempt = 0; attempt < 4; attempt++) {
    ctx.font = `800 ${headSize}px ${SERIF}`
    headLines = []
    let line = ""
    for (const word of String(data.headline || "").split(/\s+/)) {
      const next = line ? `${line} ${word}` : word
      if (ctx.measureText(next).width > innerW && line) { headLines.push(line); line = word } else { line = next }
    }
    if (line) headLines.push(line)
    if (headLines.length <= 2) break
    headSize = Math.round(headSize * 0.86)
  }
  const headLh = headSize * 1.08
  blocks.push({ h: headLines.length * headLh + (story ? 26 : 10), draw: (y) => {
    headLines.forEach((text, i) => centered(ctx, text, cx, y + (i + 1) * headLh - headLh * 0.16, `800 ${headSize}px ${SERIF}`, data.twelve ? accentInk : t.ink))
  } })

  const songSize = story ? 30 : 20
  const songH = songSize * 3.6
  const signSize = story ? 28 : 19
  const signH = data.username ? signSize * 2 : 0
  const fixed = blocks.reduce((s, b) => s + b.h, 0) + songH + signH + (story ? 30 : 12)
  const verseRoom = Math.max(60, bottom - top - fixed)
  const sizes = story ? [44, 40, 36, 33, 30] : [26, 24, 22, 20, 18]
  const verseFit = fitText(ctx, `“${data.verse || ""}”`, { sizes, weight: 400, maxWidth: innerW - (story ? 20 : 6), maxHeight: verseRoom - sizes[0] * 1.5, lineHeight: 1.4, base: { italic: true } })
  const refSize = Math.round(verseFit.size * 0.66)
  blocks.push({ h: verseFit.height + refSize * 2.4 + (story ? 16 : 6), draw: (y) => {
    verseFit.lines.forEach((line, i) => drawLines(ctx, [{ ...line, gapBefore: false }], cx - line.width / 2, y + i * verseFit.lh, { size: verseFit.size, lh: verseFit.lh, color: t.soft }))
    centered(ctx, `${data.reference || ""}  ·  KJV`, cx, y + verseFit.height + refSize * 1.5, `700 ${refSize}px ${STACK}`, theme === "dark" ? "#3cdb9d" : PINE)
  } })

  blocks.push({ h: songH, draw: (y) => {
    const bx = cardX + pad, bw = innerW, bh = songH - (story ? 14 : 6), by = y + (story ? 6 : 3)
    ctx.save()
    ctx.fillStyle = theme === "dark" ? "rgba(233,180,76,0.12)" : "#fff6e2"
    roundRect(ctx, bx, by, bw, bh, story ? 28 : 18)
    ctx.fill()
    ctx.strokeStyle = theme === "dark" ? "rgba(233,180,76,0.4)" : "#f0d595"
    ctx.lineWidth = 2
    roundRect(ctx, bx, by, bw, bh, story ? 28 : 18)
    ctx.stroke()
    ctx.restore()
    ctx.save()
    if ("letterSpacing" in ctx) ctx.letterSpacing = `${Math.round(songSize * 0.14)}px`
    centered(ctx, "🎶  SONG OF THE DAY", cx, by + bh * 0.4, `800 ${Math.round(songSize * 0.72)}px ${STACK}`, goldInk)
    ctx.restore()
    ctx.font = `700 ${songSize}px ${STACK}`
    let text = data.song || ""
    while (ctx.measureText(text).width > bw - 40 && text.length > 4) text = `${text.slice(0, -2).trimEnd()}…`
    centered(ctx, text, cx, by + bh * 0.78, `700 ${songSize}px ${STACK}`, t.ink)
  } })

  if (data.username) {
    blocks.push({ h: signH, draw: (y) => centered(ctx, `Shared by @${data.username}`, cx, y + signSize * 1.4, `600 ${signSize}px ${STACK}`, t.muted) })
  }

  const total = blocks.reduce((s, b) => s + b.h, 0)
  let y = top + Math.max(0, (bottom - top - total) / 2)
  for (const block of blocks) { block.draw(y); y += block.h }
  return canvas
}

const CHRISTMAS = {
  render: (data, opts) => renderChristmasCard(data, opts),
  title: "Share today's card",
  sub: "A picture for your Status, WhatsApp, stories and feeds. The QR code opens today's song on Brethreign, and anyone who joins counts as your invite.",
  label: (data) => `Christmas card: ${data.headline}`,
  file: (data, format) => `brethreign-christmas-${data.slug}-${format}.png`,
  testid: "christmas-card",
  sheetClass: "cel-card-sheet xmas-card-sheet"
}

export function openChristmasCard(data) {
  const sheet = new CardSheet(data, CHRISTMAS)
  sheet.open()
  return sheet
}
