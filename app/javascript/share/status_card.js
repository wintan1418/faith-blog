// A status drawn as a 1080x1920 picture for WhatsApp Status (or any story):
// the text card or photo, the author's name, and a footer with the
// Brethreign logo, a short join link and a QR code. Loaded on demand by the
// status viewer.
import { fitText, drawLines, roundRect, drawLockup, drawQR, loadImage, hexToRgba, STACK } from "./card_renderer"

const W = 1080
const H = 1920
const PAD = 84
const FOOT_H = 300

export async function renderStatusCard(status, author, data) {
  if (document.fonts?.ready) { try { await document.fonts.ready } catch (_) { /* draw anyway */ } }
  const canvas = document.createElement("canvas")
  canvas.width = W
  canvas.height = H
  const ctx = canvas.getContext("2d")

  if (status.kind === "photo") await drawPhoto(ctx, status)
  else drawText(ctx, status)

  drawAuthor(ctx, author, status.kind === "photo" ? "#ffffff" : status.color)
  drawMusic(ctx, status, status.kind === "photo" ? "#ffffff" : status.color)
  drawFooter(ctx, data)
  return canvas
}

function fillGradient(ctx, css) {
  const stops = [ ...String(css).matchAll(/(#[0-9a-f]{6})\s*(\d+)?%?/gi) ]
  if (stops.length < 2) {
    ctx.fillStyle = stops[0]?.[1] || "#0f4a36"
    ctx.fillRect(0, 0, W, H)
    return
  }
  const g = ctx.createLinearGradient(W * 0.2, 0, W * 0.8, H)
  stops.forEach(([ , color, pct ], i) => g.addColorStop(pct ? Number(pct) / 100 : i / (stops.length - 1), color))
  ctx.fillStyle = g
  ctx.fillRect(0, 0, W, H)
}

function drawText(ctx, status) {
  fillGradient(ctx, status.background)
  // A soft glow so flat colours still feel like a card.
  const glow = ctx.createRadialGradient(W * 0.8, H * 0.12, 0, W * 0.8, H * 0.12, W)
  glow.addColorStop(0, "rgba(255,255,255,0.16)")
  glow.addColorStop(1, "rgba(255,255,255,0)")
  ctx.fillStyle = glow
  ctx.fillRect(0, 0, W, H)

  const weight = status.font === "bold" ? 800 : status.font === "serif" ? 500 : 600
  const base = status.font === "serif" ? { italic: true } : {}
  const room = { top: 300, bottom: H - FOOT_H - 80 }
  const fit = fitText(ctx, status.body || "", {
    sizes: [ 104, 92, 82, 72, 64, 56, 50, 44 ], weight, maxWidth: W - PAD * 2,
    maxHeight: room.bottom - room.top, lineHeight: 1.28, base
  })
  const y = room.top + (room.bottom - room.top - fit.height) / 2
  // Centre each line.
  ctx.save()
  fit.lines.forEach((line, i) => {
    const offset = (W - PAD * 2 - line.width) / 2
    drawLines(ctx, [ line ], PAD + offset, y + i * fit.lh, { size: fit.size, weight, lh: fit.lh, color: status.color })
  })
  ctx.restore()
}

async function drawPhoto(ctx, status) {
  ctx.fillStyle = "#07120d"
  ctx.fillRect(0, 0, W, H)
  let img = null
  try { img = await loadImage(status.image) } catch (_) { img = null }
  if (!img) return

  // Blurred fill behind, then the whole photo on top.
  ctx.save()
  ctx.filter = "blur(40px) brightness(0.55)"
  cover(ctx, img, -60, -60, W + 120, H + 120)
  ctx.restore()

  const box = { x: PAD / 2, y: 260, w: W - PAD, h: H - 260 - FOOT_H - (status.body ? 260 : 90) }
  const ratio = img.naturalWidth / img.naturalHeight
  let w = box.w, h = w / ratio
  if (h > box.h) { h = box.h; w = h * ratio }
  const x = (W - w) / 2
  const y = box.y + (box.h - h) / 2
  ctx.save()
  ctx.shadowColor = "rgba(0,0,0,0.45)"
  ctx.shadowBlur = 50
  roundRect(ctx, x, y, w, h, 36)
  ctx.fillStyle = "#000"
  ctx.fill()
  ctx.restore()
  ctx.save()
  roundRect(ctx, x, y, w, h, 36)
  ctx.clip()
  ctx.drawImage(img, x, y, w, h)
  ctx.restore()

  if (status.body) {
    const fit = fitText(ctx, status.body, { sizes: [ 50, 44, 40, 36 ], weight: 600, maxWidth: W - PAD * 2, maxHeight: 210, lineHeight: 1.3 })
    const top = y + h + 44
    fit.lines.forEach((line, i) => {
      drawLines(ctx, [ line ], PAD + (W - PAD * 2 - line.width) / 2, top + i * fit.lh, { size: fit.size, weight: 600, lh: fit.lh, color: "#ffffff" })
    })
  }
}

function cover(ctx, img, x, y, w, h) {
  const ratio = img.naturalWidth / img.naturalHeight
  let dw = w, dh = w / ratio
  if (dh < h) { dh = h; dw = h * ratio }
  ctx.drawImage(img, x + (w - dw) / 2, y + (h - dh) / 2, dw, dh)
}

function drawAuthor(ctx, author, color) {
  ctx.fillStyle = color
  ctx.globalAlpha = 0.92
  ctx.font = `700 44px ${STACK}`
  ctx.textAlign = "center"
  ctx.textBaseline = "alphabetic"
  ctx.fillText(`@${author.username}`, W / 2, 170)
  ctx.globalAlpha = 1
  ctx.textAlign = "left"
}

function drawFooter(ctx, data) {
  const top = H - FOOT_H
  ctx.save()
  roundRect(ctx, PAD / 2, top, W - PAD, FOOT_H - PAD / 2, 40)
  ctx.fillStyle = "rgba(7, 18, 13, 0.82)"
  ctx.fill()
  ctx.restore()

  const qrSize = 180
  const qrX = W - PAD / 2 - 40 - qrSize
  const qrY = top + (FOOT_H - PAD / 2 - qrSize) / 2
  if (Array.isArray(data.qr) && data.qr.length) drawQR(ctx, data.qr, qrX, qrY, qrSize, "#07120d")

  const left = PAD / 2 + 44
  const logoH = 64
  drawLockup(ctx, left, top + 48, logoH, "#3cdb9d", "#f5f1e6")
  ctx.fillStyle = "#f5f1e6"
  ctx.font = `600 34px ${STACK}`
  ctx.fillText("Join me on Brethreign", left, top + 170)
  ctx.fillStyle = hexToRgba("#3cdb9d", 1)
  ctx.font = `700 30px ${STACK}`
  const link = String(data.shareBase || "brethreign.com").replace(/^https?:\/\//, "")
  const maxW = qrX - left - 24
  let text = link
  while (ctx.measureText(text).width > maxW && text.length > 12) text = text.slice(0, -2)
  if (text !== link) text = `${text.slice(0, -1)}…`
  ctx.fillText(text, left, top + 220)
}

// "♪ Holy Ground" or "♫ Song — Artist" under the name, when the status has music.
function drawMusic(ctx, status, color) {
  const line = status.song ? `♫ ${[ status.song.title, status.song.artist ].filter(Boolean).join(" — ") || "Now listening"}`
    : status.track ? `♪ ${status.track.title}` : null
  if (!line) return
  ctx.save()
  ctx.fillStyle = color
  ctx.globalAlpha = 0.8
  ctx.font = `600 32px ${STACK}`
  ctx.textAlign = "center"
  let text = line
  while (ctx.measureText(text).width > W - PAD * 2 && text.length > 8) text = text.slice(0, -2)
  if (text !== line) text = `${text.slice(0, -1)}…`
  ctx.fillText(text, W / 2, 222)
  ctx.restore()
}
