// Year One share card (/wrapped's last slide): four colour bands, the verse
// they chose in a white box, their breath type and counts in heavy type, and
// the Brethreign lockup. No prayer details, ever. Story (1080x1920) keeps
// clear of the Status bars at the top and the reply box at the bottom.
//
//   data: { type, breaths, prayedBy, verse, reference, username, year }
import { FORMATS, roundRect, drawLockup } from "./card_renderer"
import { CardSheet } from "./celebration_card"

const INK = "#08110e"
const BANDS = ["#3ddc97", "#ffd166", "#ff5a5f", "#2e6bff"]
const SANS = "Inter, system-ui, -apple-system, sans-serif"
const SERIF = "Fraunces, Georgia, serif"

function lines(ctx, text, maxWidth) {
  const out = []
  let line = ""
  for (const word of String(text).split(/\s+/)) {
    const next = line ? `${line} ${word}` : word
    if (ctx.measureText(next).width > maxWidth && line) { out.push(line); line = word } else { line = next }
  }
  if (line) out.push(line)
  return out
}

// The biggest size (from the list) at which the text fits the box.
function fit(ctx, text, font, sizes, maxWidth, maxHeight, lineHeight) {
  for (const size of sizes) {
    ctx.font = font(size)
    const rows = lines(ctx, text, maxWidth)
    if (rows.length * size * lineHeight <= maxHeight) return { rows, size }
  }
  const size = sizes[sizes.length - 1]
  ctx.font = font(size)
  const rows = lines(ctx, text, maxWidth).slice(0, Math.floor(maxHeight / (size * lineHeight)))
  return { rows, size }
}

export function renderYearCard(data, { format = "story" } = {}) {
  const f = FORMATS[format] || FORMATS.story
  const story = format === "story"
  const W = f.width, H = f.height
  const canvas = document.createElement("canvas")
  canvas.width = W
  canvas.height = H
  const ctx = canvas.getContext("2d")

  // Diagonal bands, edge to edge.
  const stops = [0, 0.34, 0.58, 0.8, 1]
  const angle = (-20 * Math.PI) / 180
  ctx.save()
  ctx.translate(W / 2, H / 2)
  ctx.rotate(angle)
  const span = Math.hypot(W, H)
  BANDS.forEach((colour, i) => {
    ctx.fillStyle = colour
    ctx.fillRect(-span, -span / 2 + span * stops[i], span * 2, span * (stops[i + 1] - stops[i]) + 2)
  })
  ctx.restore()

  const m = story ? 84 : 72
  const top = story ? 250 : 80
  const bottom = story ? H - 340 : H - 80
  const inner = W - m * 2

  // Year label
  ctx.fillStyle = INK
  ctx.font = `900 ${story ? 44 : 36}px ${SANS}`
  ctx.textBaseline = "top"
  ctx.fillText(`YEAR ONE · ${data.year || 2026}`, m, top)

  // Verse box
  let y = top + (story ? 90 : 70)
  if (data.verse) {
    const pad = story ? 44 : 32
    const verse = `“${data.verse}”`
    const { rows, size } = fit(ctx, verse, (s) => `italic 400 ${s}px ${SERIF}`, story ? [64, 58, 52, 46, 40] : [48, 42, 36, 32], inner - pad * 2, story ? 560 : 300, 1.18)
    const boxH = rows.length * size * 1.18 + pad * 2
    ctx.fillStyle = "#ffffff"
    roundRect(ctx, m, y, inner, boxH, 36)
    ctx.fill()
    ctx.fillStyle = INK
    ctx.font = `italic 400 ${size}px ${SERIF}`
    rows.forEach((row, i) => ctx.fillText(row, m + pad, y + pad + i * size * 1.18))
    y += boxH + 22
    if (data.reference) {
      ctx.font = `800 ${story ? 34 : 28}px ${SANS}`
      ctx.fillText(data.reference, m + 8, y)
    }
  }

  // Heavy lines, sitting on the bottom of the safe area.
  const facts = [String(data.type || "").toUpperCase(), `${Number(data.breaths || 0).toLocaleString("en-US")} BREATHS`]
  if (Number(data.prayedBy) > 0) facts.push(`${Number(data.prayedBy).toLocaleString("en-US")} PRAYED FOR ME`)
  const size = story ? 92 : 70
  ctx.font = `900 ${size}px ${SANS}`
  let factSize = size
  while (facts.some((t) => ctx.measureText(t).width > inner) && factSize > 40) { factSize -= 4; ctx.font = `900 ${factSize}px ${SANS}` }
  const lockH = story ? 64 : 52
  let fy = bottom - lockH - 40 - facts.length * factSize * 1.0
  ctx.fillStyle = INK
  facts.forEach((t) => { ctx.fillText(t, m, fy); fy += factSize * 1.0 })

  drawLockup(ctx, m, bottom - lockH, lockH, INK, INK)
  ctx.font = `700 ${story ? 32 : 28}px ${SANS}`
  ctx.textAlign = "right"
  ctx.textBaseline = "middle"
  ctx.fillText("brethreign.com", W - m, bottom - lockH / 2)
  return canvas
}

const YEAR_ONE = {
  render: (data, opts) => renderYearCard(data, opts),
  title: "Share your Year One",
  sub: "A picture for your Status, WhatsApp, stories and feeds. No prayer details are on it.",
  label: (data) => `Year One card: ${data.type}`,
  file: (data, format) => `brethreign-year-one-${format}.png`,
  testid: "year-card",
  sheetClass: "cel-card-sheet"
}

export function openYearCard(data) {
  const sheet = new CardSheet(data, YEAR_ONE)
  sheet.open()
  return sheet
}
