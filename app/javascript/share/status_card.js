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
  else if (status.kind === "shared") await drawShared(ctx, status)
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
  const sizes = [ 104, 92, 82, 72, 64, 56, 50, 44, 40, 36, 33 ]
  let fit = fitText(ctx, status.body || "", { sizes, weight, maxWidth: W - PAD * 2, maxHeight: room.bottom - room.top, lineHeight: 1.28, base })
  // Still too long at the smallest size: cut it and point to the full text.
  if (fit.clipped) {
    fit = fitText(ctx, status.body || "", { sizes, weight, maxWidth: W - PAD * 2, maxHeight: room.bottom - room.top, lineHeight: 1.28, base, reserveLines: 1.6 })
  }
  const more = fit.clipped ? Math.round(fit.lh * 1.6) : 0
  const y = room.top + (room.bottom - room.top - fit.height - more) / 2
  ctx.save()
  fit.lines.forEach((line, i) => {
    const offset = (W - PAD * 2 - line.width) / 2
    drawLines(ctx, [ line ], PAD + offset, y + i * fit.lh, { size: fit.size, weight, lh: fit.lh, color: status.color })
  })
  if (fit.clipped) {
    ctx.font = `700 ${Math.max(30, Math.round(fit.size * 0.85))}px ${STACK}`
    ctx.fillStyle = status.color
    ctx.globalAlpha = 0.85
    ctx.textAlign = "center"
    ctx.fillText("… Read more on Brethreign", W / 2, y + fit.height + fit.lh * 1.1)
  }
  ctx.restore()
}

// The whole photo on a blurred copy of itself; the caption in a band at the
// bottom of the photo area (left-aligned, at most four lines), like the viewer.
async function drawPhoto(ctx, status) {
  ctx.fillStyle = "#07120d"
  ctx.fillRect(0, 0, W, H)
  let img = null
  try { img = await loadImage(status.image) } catch (_) { img = null }
  if (!img) return

  // Behind the photo: a glow in its main colour, never the picture itself.
  const [ r, g, b ] = averageOf(img)
  const mix = (k) => `rgb(${Math.round(r * k)}, ${Math.round(g * k)}, ${Math.round(b * k)})`
  const glow = ctx.createRadialGradient(W / 2, H * 0.38, 0, W / 2, H * 0.38, H * 0.75)
  glow.addColorStop(0, mix(0.85))
  glow.addColorStop(0.45, mix(0.45))
  glow.addColorStop(0.75, mix(0.18))
  glow.addColorStop(1, "#050b08")
  ctx.fillStyle = glow
  ctx.fillRect(0, 0, W, H)

  // The caption gets its own band under the picture (never over it, so text
  // inside card pictures stays readable); the picture fits the space above.
  const top = 260
  const bottom = H - FOOT_H - 40
  let caption = null
  if (status.body) {
    const fit = fitText(ctx, status.body, { sizes: [ 44, 40, 36, 33 ], weight: 600, maxWidth: W - PAD - 72, maxHeight: 4 * Math.round(33 * 1.35), lineHeight: 1.35 })
    const lines = fit.lines.slice(0, 4)
    caption = { fit, lines, height: lines.length * fit.lh + 64 }
  }
  const areaH = bottom - top - (caption ? caption.height + 24 : 0)
  const areaW = W - PAD
  const ratio = img.naturalWidth / img.naturalHeight
  let w = areaW, h = w / ratio
  if (h > areaH) { h = areaH; w = h * ratio }
  const x = (W - w) / 2
  const y = top + (areaH - h) / 2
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

  if (!caption) return
  const bandY = top + areaH + 24
  ctx.save()
  roundRect(ctx, PAD / 2, bandY, W - PAD, caption.height, 32)
  ctx.fillStyle = "rgba(0,0,0,0.55)"
  ctx.fill()
  ctx.restore()
  drawLines(ctx, caption.lines, PAD / 2 + 36, bandY + 32, { size: caption.fit.size, weight: 600, lh: caption.fit.lh, color: "#ffffff" })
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

// A shared breath: a white card on evergreen with the author, the excerpt and
// the photo if there is one; the sharer's caption under it.
async function drawShared(ctx, status) {
  fillGradient(ctx, "linear-gradient(160deg,#0f4a36 0%,#07120d 100%)")
  const c = status.shared
  if (!c) return
  const x = PAD, w = W - PAD * 2
  let y = 300
  let img = null
  if (c.image) { try { img = await loadImage(c.image) } catch (_) { img = null } }
  const textW = w - 96
  const body = fitText(ctx, [ c.title, c.excerpt ].filter(Boolean).join("\n"), { sizes: [ 46, 42, 38, 34 ], weight: 500, maxWidth: textW, maxHeight: img ? 330 : 640, lineHeight: 1.4 })
  const imgH = img ? Math.min(560, Math.round(textW / (img.naturalWidth / img.naturalHeight))) : 0
  const cardH = 48 + 70 + 28 + body.height + (img ? imgH + 32 : 0) + 96
  ctx.save()
  ctx.shadowColor = "rgba(0,0,0,0.4)"
  ctx.shadowBlur = 50
  roundRect(ctx, x, y, w, cardH, 40)
  ctx.fillStyle = "#ffffff"
  ctx.fill()
  ctx.restore()
  ctx.fillStyle = "#07120d"
  ctx.font = `800 40px ${STACK}`
  ctx.fillText(c.author, x + 48, y + 48 + 44)
  let cy = y + 48 + 70 + 28
  drawLines(ctx, body.lines, x + 48, cy, { size: body.size, weight: 500, lh: body.lh, color: "#22302a" })
  cy += body.height + 16
  if (img) {
    ctx.save()
    roundRect(ctx, x + 48, cy, textW, imgH, 24)
    ctx.clip()
    cover(ctx, img, x + 48, cy, textW, imgH)
    ctx.restore()
    cy += imgH + 16
  }
  ctx.fillStyle = "#0d6a4b"
  ctx.font = `800 32px ${STACK}`
  ctx.fillText("Read it on Brethreign", x + 48, y + cardH - 44)
  if (status.body) {
    const cap = fitText(ctx, status.body, { sizes: [ 44, 40, 36 ], weight: 600, maxWidth: w, maxHeight: 200, lineHeight: 1.35 })
    cap.lines.forEach((line, i) => drawLines(ctx, [ line ], x + (w - line.width) / 2, y + cardH + 50 + i * cap.lh, { size: cap.size, weight: 600, lh: cap.lh, color: "#f5f1e6" }))
  }
}

function averageOf(img) {
  try {
    const c = document.createElement("canvas")
    c.width = c.height = 8
    const x = c.getContext("2d", { willReadFrequently: true })
    x.drawImage(img, 0, 0, 8, 8)
    const d = x.getImageData(0, 0, 8, 8).data
    let r = 0, g = 0, b = 0
    for (let i = 0; i < d.length; i += 4) { r += d[i]; g += d[i + 1]; b += d[i + 2] }
    const n = d.length / 4
    return [ r / n, g / n, b / n ]
  } catch (_) {
    return [ 29, 90, 68 ]
  }
}
