// Advent on Brethreign: today's door as a picture for status and feeds — the
// door, the verse, the kind act and a QR code that opens the door on
// Brethreign (with the sharer's invite). Story (1080x1920) or Square
// (1080x1080), light or dark; shared through the same sheet as the
// celebration cards (share/celebration_card.js). Loaded on demand.

import { FORMATS, STACK, THEMES, drawLines, fitText, roundRect, drawLockup, drawQR, hexToRgba } from "./card_renderer"
import { CardSheet } from "./celebration_card"

const SERIF = `Fraunces, "Playfair Display", Georgia, "Times New Roman", serif`
const RED = "#b3122e"
const GOLD = "#e9b44c"
const EVERGREEN = "#0b2a1e"
const PINE = "#0e5c43"
const CARD_FORMATS = { story: FORMATS.story, square: FORMATS.square }

function centered(ctx, text, cx, y, font, color) {
  ctx.font = font
  ctx.fillStyle = color
  ctx.textAlign = "center"
  ctx.textBaseline = "alphabetic"
  ctx.fillText(text, cx, y)
}

// The evergreen band with snow and the red door.
function drawDoorBand(ctx, data, x, y, w, h, r, story) {
  ctx.save()
  roundRect(ctx, x, y, w, h, r)
  ctx.clip()
  const g = ctx.createLinearGradient(x, y, x, y + h)
  g.addColorStop(0, "#134a35")
  g.addColorStop(1, EVERGREEN)
  ctx.fillStyle = g
  ctx.fillRect(x, y, w, h)
  const glow = ctx.createRadialGradient(x + w / 2, y + h * 0.55, 0, x + w / 2, y + h * 0.55, w * 0.55)
  glow.addColorStop(0, "rgba(233,180,76,0.28)")
  glow.addColorStop(1, "rgba(233,180,76,0)")
  ctx.fillStyle = glow
  ctx.fillRect(x, y, w, h)
  // Snow: a fixed scatter, so every card for the day looks the same.
  let seed = 11 + Number(data.day || 1)
  const rand = () => { seed = (seed * 9301 + 49297) % 233280; return seed / 233280 }
  ctx.fillStyle = "#fffdf7"
  for (let i = 0; i < (story ? 70 : 46); i++) {
    ctx.globalAlpha = 0.25 + rand() * 0.6
    ctx.beginPath()
    ctx.arc(x + rand() * w, y + rand() * h, 1.5 + rand() * (story ? 4.5 : 3.5), 0, Math.PI * 2)
    ctx.fill()
  }
  ctx.globalAlpha = 1
  // Sprinkles along the bottom edge.
  const colors = [RED, GOLD, "#3cdb9d"]
  for (let sx = x + 18, i = 0; sx < x + w - 18; sx += story ? 46 : 34, i++) {
    ctx.fillStyle = colors[i % 3]
    roundRect(ctx, sx, y + h - (story ? 18 : 13), story ? 22 : 16, story ? 7 : 5, 3)
    ctx.fill()
  }
  ctx.restore()

  // The door.
  const dh = h * 0.62, dw = dh * 0.74
  const dx = x + (w - dw) / 2, dy = y + (h - dh) / 2 + (story ? 26 : 14)
  ctx.save()
  ctx.shadowColor = "rgba(0,0,0,0.45)"
  ctx.shadowBlur = 40
  ctx.shadowOffsetY = 16
  ctx.fillStyle = RED
  roundRect(ctx, dx, dy, dw, dh, dw * 0.16)
  ctx.fill()
  ctx.restore()
  ctx.save()
  ctx.setLineDash([story ? 18 : 12, story ? 12 : 8])
  ctx.lineWidth = story ? 6 : 4
  ctx.strokeStyle = GOLD
  roundRect(ctx, dx + 14, dy + 14, dw - 28, dh - 28, dw * 0.12)
  ctx.stroke()
  ctx.restore()
  ctx.save()
  if ("letterSpacing" in ctx) ctx.letterSpacing = `${story ? 8 : 5}px`
  centered(ctx, "DOOR", x + w / 2, dy + dh * 0.3, `700 ${Math.round(dh * 0.085)}px ${STACK}`, "#fbe3b0")
  ctx.restore()
  centered(ctx, String(data.day), x + w / 2, dy + dh * 0.78, `800 ${Math.round(dh * 0.48)}px ${SERIF}`, "#fffdf7")
  // Kicker over the door.
  ctx.save()
  if ("letterSpacing" in ctx) ctx.letterSpacing = `${story ? 6 : 4}px`
  centered(ctx, "ADVENT ON BRETHREIGN", x + w / 2, y + (story ? 70 : 46), `700 ${story ? 26 : 19}px ${STACK}`, GOLD)
  ctx.restore()
}

// data: { day, verse, reference, act, countdown, username, qr }
export function renderAdventCard(data, { format = "story", theme = "light" } = {}) {
  const f = CARD_FORMATS[format] || CARD_FORMATS.story
  const t = THEMES[theme] || THEMES.light
  const story = format === "story"
  const canvas = document.createElement("canvas")
  canvas.width = f.width
  canvas.height = f.height
  const ctx = canvas.getContext("2d")
  const W = f.width, H = f.height
  const accentInk = theme === "dark" ? "#ff8a9a" : RED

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
  const bandH = story ? 640 : 300
  drawDoorBand(ctx, data, cardX + 16, cardY + 16, cardW - 32, bandH, r - 12, story)

  // Foot: logo + address, QR to today's door.
  const qrSize = story ? 196 : 124
  const footY = cardY + cardH - pad - qrSize
  const lockH = story ? 58 : 38
  drawLockup(ctx, cardX + pad, footY + (qrSize - lockH) / 2 - (story ? 22 : 14), lockH, theme === "dark" ? "#3cdb9d" : PINE, t.ink)
  ctx.font = `600 ${story ? 29 : 20}px ${STACK}`
  ctx.fillStyle = t.muted
  ctx.textAlign = "left"
  ctx.textBaseline = "alphabetic"
  ctx.fillText("Open today's door free", cardX + pad + 2, footY + (qrSize + lockH) / 2 + (story ? 22 : 14))
  ctx.font = `700 ${story ? 29 : 20}px ${STACK}`
  ctx.fillStyle = accentInk
  ctx.fillText("brethreign.com/advent", cardX + pad + 2, footY + (qrSize + lockH) / 2 + (story ? 62 : 40))
  if (data.qr?.length) drawQR(ctx, data.qr, cardX + cardW - pad - qrSize, footY, qrSize, "#14201b")
  ctx.strokeStyle = t.line
  ctx.lineWidth = 2
  const ruleY = footY - (story ? 44 : 24)
  ctx.beginPath(); ctx.moveTo(cardX + pad, ruleY); ctx.lineTo(cardX + cardW - pad, ruleY); ctx.stroke()

  // Body between the band and the foot: countdown, verse, kind act, sharer.
  const top = cardY + 16 + bandH + (story ? 56 : 28)
  const bottom = ruleY - (story ? 40 : 20)
  const blocks = []
  const kick = story ? 27 : 19
  blocks.push({ h: kick * 1.9, draw: (y) => {
    ctx.save()
    if ("letterSpacing" in ctx) ctx.letterSpacing = `${Math.round(kick * 0.16)}px`
    centered(ctx, String(data.countdown || "").toUpperCase(), cx, y + kick, `700 ${kick}px ${STACK}`, accentInk)
    ctx.restore()
  } })

  const actSize = story ? 34 : 22
  ctx.font = `600 ${actSize}px ${STACK}`
  const actFit = fitText(ctx, data.act || "", { sizes: story ? [34, 31, 28] : [22, 20, 18], weight: 600, maxWidth: innerW - (story ? 80 : 50), maxHeight: story ? 140 : 70, lineHeight: 1.35 })
  const actLabel = story ? 22 : 15
  const actBoxH = actFit.height + actLabel * 2.4 + (story ? 52 : 30)
  const signSize = story ? 30 : 20
  const signH = data.username ? signSize * 2 : 0
  const fixed = blocks.reduce((s, b) => s + b.h, 0) + actBoxH + signH + (story ? 40 : 18)
  const verseRoom = Math.max(60, bottom - top - fixed)

  const sizes = story ? [52, 48, 44, 40, 36, 33] : [30, 28, 26, 24, 22, 20]
  const verseFit = fitText(ctx, `“${data.verse || ""}”`, { sizes, weight: 400, maxWidth: innerW - (story ? 30 : 10), maxHeight: verseRoom - sizes[0] * 1.5, lineHeight: 1.42, base: { italic: true } })
  const refSize = Math.round(verseFit.size * 0.66)
  blocks.push({ h: verseFit.height + refSize * 2.4 + (story ? 20 : 8), draw: (y) => {
    verseFit.lines.forEach((line, i) => drawLines(ctx, [{ ...line, gapBefore: false }], cx - line.width / 2, y + i * verseFit.lh, { size: verseFit.size, lh: verseFit.lh, color: t.soft }))
    centered(ctx, `${data.reference || ""}  ·  KJV`, cx, y + verseFit.height + refSize * 1.5, `700 ${refSize}px ${STACK}`, theme === "dark" ? "#3cdb9d" : PINE)
  } })

  blocks.push({ h: actBoxH + (story ? 24 : 12), draw: (y) => {
    const bx = cardX + pad, bw = innerW, by = y + (story ? 12 : 6)
    ctx.save()
    ctx.fillStyle = theme === "dark" ? "rgba(233,180,76,0.12)" : "#fff6e2"
    roundRect(ctx, bx, by, bw, actBoxH, story ? 28 : 18)
    ctx.fill()
    ctx.strokeStyle = theme === "dark" ? "rgba(233,180,76,0.4)" : "#f0d595"
    ctx.lineWidth = 2
    roundRect(ctx, bx, by, bw, actBoxH, story ? 28 : 18)
    ctx.stroke()
    ctx.restore()
    ctx.save()
    if ("letterSpacing" in ctx) ctx.letterSpacing = `${Math.round(actLabel * 0.18)}px`
    centered(ctx, "TODAY'S KIND ACT", cx, by + (story ? 26 : 15) + actLabel, `800 ${actLabel}px ${STACK}`, theme === "dark" ? GOLD : "#8a5a12")
    ctx.restore()
    const ay = by + (story ? 26 : 15) + actLabel * 2.1
    actFit.lines.forEach((line, i) => drawLines(ctx, [{ ...line, gapBefore: false }], cx - line.width / 2, ay + i * actFit.lh, { size: actFit.size, weight: 600, lh: actFit.lh, color: t.ink }))
  } })

  if (data.username) {
    blocks.push({ h: signH, draw: (y) => centered(ctx, `Shared by @${data.username}`, cx, y + signSize * 1.4, `600 ${signSize}px ${STACK}`, t.muted) })
  }

  const total = blocks.reduce((s, b) => s + b.h, 0)
  let y = top + Math.max(0, (bottom - top - total) / 2)
  for (const block of blocks) { block.draw(y); y += block.h }
  return canvas
}

const ADVENT = {
  render: (data, opts) => renderAdventCard(data, opts),
  title: "Share today's door",
  sub: "A picture for your status, stories and feeds. The QR code opens today's door on Brethreign, and anyone who joins counts as your invite.",
  label: (data) => `Advent door ${data.day} card`,
  file: (data, format) => `brethreign-advent-door-${data.day}-${format}.png`,
  testid: "advent-card",
  sheetClass: "cel-card-sheet adv-card-sheet"
}

export function openAdventCard(data) {
  const sheet = new CardSheet(data, ADVENT)
  sheet.open()
  return sheet
}
