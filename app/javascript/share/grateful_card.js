// #31DaysOfGrateful: a member's thanks for the day as a picture for status
// and feeds — "Day 7 of 31", the 31-day progress, what they're grateful for,
// their streak and a QR code to the challenge (with their invite). Story
// (1080x1920) or Square (1080x1080), light or dark, shared through the same
// sheet as the celebration and Advent cards. Loaded on demand.

import { FORMATS, STACK, THEMES, drawLines, fitText, roundRect, drawLockup, drawQR, hexToRgba } from "./card_renderer"
import { CardSheet } from "./celebration_card"

const SERIF = `Fraunces, "Playfair Display", Georgia, "Times New Roman", serif`
const GOLD = "#e9b44c"
const GOLD_DEEP = "#8a5a12"
const CREAM = "#fffdf7"
const EVERGREEN = "#0b2a1e"
const PINE = "#0e5c43"
const RED = "#b3122e"
const CARD_FORMATS = { story: FORMATS.story, square: FORMATS.square }

function centered(ctx, text, cx, y, font, color, spacing = 0) {
  ctx.save()
  if (spacing && "letterSpacing" in ctx) ctx.letterSpacing = `${spacing}px`
  ctx.font = font
  ctx.fillStyle = color
  ctx.textAlign = "center"
  ctx.textBaseline = "alphabetic"
  ctx.fillText(text, cx, y)
  ctx.restore()
}

// The evergreen band: sunrise glow, gold confetti, "Day N of 31" and the
// 31 days as dots (gold where done, a ring on today).
function drawBand(ctx, data, x, y, w, h, r, story) {
  ctx.save()
  roundRect(ctx, x, y, w, h, r)
  ctx.clip()
  const g = ctx.createLinearGradient(x, y, x, y + h)
  g.addColorStop(0, "#134a35")
  g.addColorStop(1, EVERGREEN)
  ctx.fillStyle = g
  ctx.fillRect(x, y, w, h)
  // Sunrise from the bottom.
  const sun = ctx.createRadialGradient(x + w / 2, y + h * 1.05, 0, x + w / 2, y + h * 1.05, w * 0.85)
  sun.addColorStop(0, "rgba(255,196,92,0.55)")
  sun.addColorStop(0.45, "rgba(233,180,76,0.18)")
  sun.addColorStop(1, "rgba(233,180,76,0)")
  ctx.fillStyle = sun
  ctx.fillRect(x, y, w, h)
  // Rays.
  ctx.save()
  ctx.translate(x + w / 2, y + h * 1.05)
  for (let i = 0; i < 14; i++) {
    ctx.rotate(Math.PI / 14)
    ctx.fillStyle = `rgba(255,214,140,${i % 2 ? 0.05 : 0.09})`
    ctx.beginPath()
    ctx.moveTo(0, 0)
    ctx.lineTo(-w * 0.07, -h * 1.6)
    ctx.lineTo(w * 0.07, -h * 1.6)
    ctx.closePath()
    ctx.fill()
  }
  ctx.restore()
  // Confetti: the same scatter for a given day.
  let seed = 7 + Number(data.day || 1) * 13
  const rand = () => { seed = (seed * 9301 + 49297) % 233280; return seed / 233280 }
  const colors = [GOLD, CREAM, "#ffd27a", "#3cdb9d", "#ff8a9a"]
  for (let i = 0; i < (story ? 46 : 30); i++) {
    const px = x + rand() * w, py = y + rand() * h * 0.62
    // Keep the middle clear for the title and the day.
    if (px > x + w * 0.16 && px < x + w * 0.84 && py > y + h * 0.08) continue
    ctx.globalAlpha = 0.35 + rand() * 0.55
    ctx.fillStyle = colors[i % colors.length]
    ctx.save()
    ctx.translate(px, py)
    ctx.rotate(rand() * Math.PI)
    const s = (story ? 7 : 5) + rand() * (story ? 9 : 6)
    if (i % 3 === 0) { ctx.beginPath(); ctx.arc(0, 0, s / 2, 0, Math.PI * 2); ctx.fill() } else ctx.fillRect(-s / 2, -s / 5, s, s / 2.5)
    ctx.restore()
  }
  ctx.globalAlpha = 1
  ctx.restore()

  const cx = x + w / 2
  centered(ctx, "#31DAYSOFGRATEFUL", cx, y + (story ? 92 : 52), `800 ${story ? 30 : 20}px ${STACK}`, GOLD, story ? 7 : 4)
  // "Day 7" big, "of 31" in gold italic.
  const daySize = story ? 210 : 112
  const dayText = `Day ${data.day}`
  ctx.font = `800 ${daySize}px ${SERIF}`
  const dw = ctx.measureText(dayText).width
  ctx.font = `italic 500 ${Math.round(daySize * 0.36)}px ${SERIF}`
  const ow = ctx.measureText(" of 31").width
  const startX = cx - (dw + ow) / 2
  const baseY = y + (story ? 330 : 170)
  ctx.save()
  ctx.shadowColor = "rgba(0,0,0,0.35)"
  ctx.shadowBlur = 24
  ctx.shadowOffsetY = 8
  ctx.font = `800 ${daySize}px ${SERIF}`
  ctx.fillStyle = CREAM
  ctx.textAlign = "left"
  ctx.fillText(dayText, startX, baseY)
  ctx.restore()
  ctx.font = `italic 500 ${Math.round(daySize * 0.36)}px ${SERIF}`
  ctx.fillStyle = GOLD
  ctx.textAlign = "left"
  ctx.fillText(" of 31", startX + dw, baseY)

  // The 31 days: 16 + 15 dots on two rows.
  const done = new Set((data.days || []).map(Number))
  const rows = [16, 15]
  const dot = story ? 40 : 24, gap = story ? 14 : 9
  let dy = baseY + (story ? 70 : 34)
  let n = 1
  rows.forEach((count) => {
    const rowW = count * dot + (count - 1) * gap
    let dx = cx - rowW / 2
    for (let i = 0; i < count; i++, n++) {
      const ccx = dx + dot / 2, ccy = dy + dot / 2
      ctx.beginPath()
      ctx.arc(ccx, ccy, dot / 2, 0, Math.PI * 2)
      if (done.has(n)) {
        ctx.fillStyle = GOLD
        ctx.fill()
      } else if (n <= Number(data.day)) {
        ctx.strokeStyle = "rgba(255,253,247,0.45)"
        ctx.lineWidth = story ? 3 : 2
        ctx.stroke()
      } else {
        ctx.fillStyle = "rgba(255,253,247,0.10)"
        ctx.fill()
      }
      if (n === Number(data.day)) {
        ctx.beginPath()
        ctx.arc(ccx, ccy, dot / 2 + (story ? 7 : 4), 0, Math.PI * 2)
        ctx.strokeStyle = CREAM
        ctx.lineWidth = story ? 4 : 3
        ctx.stroke()
      }
      dx += dot + gap
    }
    dy += dot + gap
  })
}

// data: { day, body, prompt, days, streak, name, username, link, qr }
export function renderGratefulCard(data, { format = "story", theme = "light" } = {}) {
  const f = CARD_FORMATS[format] || CARD_FORMATS.story
  const t = THEMES[theme] || THEMES.light
  const story = format === "story"
  const dark = theme === "dark"
  const canvas = document.createElement("canvas")
  canvas.width = f.width
  canvas.height = f.height
  const ctx = canvas.getContext("2d")
  const W = f.width, H = f.height

  // Warm frame.
  const frame = ctx.createLinearGradient(0, 0, 0, H)
  frame.addColorStop(0, dark ? "#120d06" : "#fff2d6")
  frame.addColorStop(1, dark ? "#07100d" : "#f6e3bd")
  ctx.fillStyle = frame
  ctx.fillRect(0, 0, W, H)
  const wash = ctx.createRadialGradient(W * 0.5, H, 0, W * 0.5, H, H * 0.9)
  wash.addColorStop(0, hexToRgba(GOLD, dark ? 0.18 : 0.35))
  wash.addColorStop(1, hexToRgba(GOLD, 0))
  ctx.fillStyle = wash
  ctx.fillRect(0, 0, W, H)

  const m = story ? 64 : 40
  const pad = story ? 72 : 48
  const r = story ? 48 : 36
  const cardX = m, cardY = m, cardW = W - m * 2, cardH = H - m * 2
  ctx.save()
  ctx.shadowColor = dark ? "rgba(0,0,0,0.6)" : "rgba(120,80,10,0.22)"
  ctx.shadowBlur = 60
  ctx.shadowOffsetY = 18
  ctx.fillStyle = t.card
  roundRect(ctx, cardX, cardY, cardW, cardH, r)
  ctx.fill()
  ctx.restore()

  const innerW = cardW - pad * 2
  const cx = W / 2
  const bandH = story ? 560 : 288
  drawBand(ctx, data, cardX + 16, cardY + 16, cardW - 32, bandH, r - 12, story)

  // Foot: logo, the challenge address, QR, and a quiet line for giving.
  const qrSize = story ? 196 : 124
  const giveH = story ? 46 : 0
  const footY = cardY + cardH - pad - qrSize - giveH
  const lockH = story ? 58 : 38
  drawLockup(ctx, cardX + pad, footY + (qrSize - lockH) / 2 - (story ? 22 : 14), lockH, dark ? "#3cdb9d" : PINE, t.ink)
  ctx.font = `600 ${story ? 29 : 20}px ${STACK}`
  ctx.fillStyle = t.muted
  ctx.textAlign = "left"
  ctx.textBaseline = "alphabetic"
  ctx.fillText("Count your blessings with me", cardX + pad + 2, footY + (qrSize + lockH) / 2 + (story ? 22 : 14))
  ctx.font = `700 ${story ? 29 : 20}px ${STACK}`
  ctx.fillStyle = dark ? GOLD : GOLD_DEEP
  ctx.fillText("brethreign.com/grateful", cardX + pad + 2, footY + (qrSize + lockH) / 2 + (story ? 62 : 40))
  if (data.qr?.length) drawQR(ctx, data.qr, cardX + cardW - pad - qrSize, footY, qrSize, "#14201b")
  if (story) centered(ctx, "Grateful for Brethreign too? brethreign.com/give", cx, cardY + cardH - pad + 10, `600 22px ${STACK}`, t.muted)
  ctx.strokeStyle = t.line
  ctx.lineWidth = 2
  const ruleY = footY - (story ? 44 : 24)
  ctx.beginPath(); ctx.moveTo(cardX + pad, ruleY); ctx.lineTo(cardX + cardW - pad, ruleY); ctx.stroke()

  // Body: "I'M GRATEFUL FOR", the words, who said it, the streak.
  const top = cardY + 16 + bandH + (story ? 50 : 24)
  const bottom = ruleY - (story ? 36 : 18)
  const label = story ? 27 : 18
  const signSize = story ? 31 : 20
  const pillH = data.streak > 1 ? (story ? 64 : 0) : 0
  const fixed = label * 2.2 + signSize * 2.2 + pillH + (story ? 30 : 10)
  const room = Math.max(80, bottom - top - fixed)
  const sizes = story ? [96, 88, 80, 72, 64, 58, 52, 46, 41, 37] : [58, 52, 46, 41, 36, 32, 28, 25, 22]
  const fit = fitText(ctx, `${data.body || ""}`, { sizes, weight: 500, maxWidth: innerW - (story ? 20 : 0), maxHeight: room, lineHeight: 1.25, base: { italic: true } })

  const blocks = []
  blocks.push({ h: label * 2.2, draw: (yy) => centered(ctx, "I'M GRATEFUL FOR", cx, yy + label * 1.2, `800 ${label}px ${STACK}`, dark ? GOLD : RED, Math.round(label * 0.2)) })
  blocks.push({ h: fit.height + (story ? 16 : 6), draw: (yy) => {
    ctx.save()
    fit.lines.forEach((line, i) => {
      ctx.font = `italic 500 ${fit.size}px ${SERIF}`
      drawLines(ctx, [{ ...line, gapBefore: false }], cx - line.width / 2, yy + i * fit.lh, { size: fit.size, weight: 500, lh: fit.lh, color: t.ink })
    })
    ctx.restore()
  } })
  blocks.push({ h: signSize * 2.2, draw: (yy) => {
    const named = data.name && data.name !== data.username
    const who = data.username ? (named ? `— ${data.name}  ·  @${data.username}` : `— @${data.username}`) : "— a grateful heart"
    centered(ctx, who, cx, yy + signSize * 1.5, `600 ${signSize}px ${STACK}`, t.muted)
  } })
  if (pillH) {
    blocks.push({ h: pillH, draw: (yy) => {
      const text = `🔥 ${data.streak} days in a row`
      ctx.font = `800 26px ${STACK}`
      const pw = ctx.measureText(text).width + 48
      ctx.fillStyle = dark ? "rgba(233,180,76,0.16)" : "#fff2d6"
      roundRect(ctx, cx - pw / 2, yy + 6, pw, 50, 25)
      ctx.fill()
      centered(ctx, text, cx, yy + 41, `800 26px ${STACK}`, dark ? GOLD : GOLD_DEEP)
    } })
  }
  const total = blocks.reduce((s, b) => s + b.h, 0)
  let y = top + Math.max(0, (bottom - top - total) / 2)
  for (const block of blocks) { block.draw(y); y += block.h }
  return canvas
}

const GRATEFUL = {
  render: (data, opts) => renderGratefulCard(data, opts),
  title: "Share your thanks",
  sub: "A picture for your status, stories and feeds. The QR code opens #31DaysOfGrateful on Brethreign, and anyone who joins counts as your invite.",
  label: (data) => `Day ${data.day} gratitude card`,
  file: (data, format) => `brethreign-grateful-day-${data.day}-${format}.png`,
  testid: "grateful-card",
  sheetClass: "cel-card-sheet adv-card-sheet"
}

export function openGratefulCard(data) {
  const sheet = new CardSheet(data, GRATEFUL)
  sheet.open()
  return sheet
}
