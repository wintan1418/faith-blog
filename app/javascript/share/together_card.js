// 21 Days Together: the day's share card, a 1080x1350 picture for status,
// stories and feeds. Most days wear the "Join me." layout (an orbit of
// people around YOU, the day's line in gold, the 21 days as dots); Day 1 and
// the other faith days wear the sunrise ("God first. Then the year.",
// Proverbs 16:3). Always dark: it's a picture, with frosted glass panels
// (glassPanel) under the words and along the foot. Loaded on demand.

import { roundRect, glassPanel } from "./card_renderer"

export const WIDTH = 1080
export const HEIGHT = 1350

const GROUND = "#050d09"
const GOLD = "#f4b740"
const MINT = "#3ddc97"
const INK = "#eef5f1"
const MUTED = "#a9bdb4"
const DIM = "#a9b8b1"
const DEEP = "#062016"
const HEAD = `"Inter Tight", Inter, system-ui, -apple-system, "Segoe UI", Roboto, Arial, sans-serif`
const MONO = `"JetBrains Mono", ui-monospace, Menlo, Consolas, monospace`
const SERIF = `Newsreader, Georgia, "Times New Roman", serif`
const PAD_X = 72

export async function loadCardFonts() {
  const fonts = document.fonts
  if (!fonts?.load) return
  await Promise.all(["900 96px 'Inter Tight'", "800 48px 'Inter Tight'", "700 24px 'JetBrains Mono'",
    "italic 500 48px Newsreader", "600 32px Sora"].map((f) => fonts.load(f).catch(() => null)))
}

function text(ctx, value, x, y, { font, color, spacing = 0, align = "left" }) {
  ctx.save()
  if ("letterSpacing" in ctx) ctx.letterSpacing = `${spacing}px`
  ctx.font = font
  ctx.fillStyle = color
  ctx.textAlign = align
  ctx.textBaseline = "alphabetic"
  ctx.fillText(value, x, y)
  const width = ctx.measureText(value).width
  ctx.restore()
  return width
}

function measure(ctx, value, font, spacing = 0) {
  ctx.save()
  if ("letterSpacing" in ctx) ctx.letterSpacing = `${spacing}px`
  ctx.font = font
  const width = ctx.measureText(value).width
  ctx.restore()
  return width
}

function wrapLines(ctx, value, font, maxWidth, spacing = 0) {
  const words = `${value || ""}`.split(/\s+/).filter(Boolean)
  const lines = []
  let line = ""
  for (const word of words) {
    const next = line ? `${line} ${word}` : word
    if (line && measure(ctx, next, font, spacing) > maxWidth) {
      lines.push(line)
      line = word
    } else {
      line = next
    }
  }
  if (line) lines.push(line)
  return lines
}

// The largest size (from `sizes`) at which `value` fits in `maxLines`.
function fit(ctx, value, { weight, family, sizes, maxWidth, maxLines, italic = false, spacing = 0 }) {
  for (const size of sizes) {
    const font = `${italic ? "italic " : ""}${weight} ${size}px ${family}`
    const lines = wrapLines(ctx, value, font, maxWidth, spacing * size)
    if (lines.length <= maxLines) return { font, size, lines }
  }
  const size = sizes[sizes.length - 1]
  const font = `${italic ? "italic " : ""}${weight} ${size}px ${family}`
  return { font, size, lines: wrapLines(ctx, value, font, maxWidth, spacing * size).slice(0, maxLines) }
}

function glow(ctx, x, y, rx, ry, color, alpha) {
  ctx.save()
  ctx.translate(x, y)
  ctx.scale(1, ry / rx)
  const g = ctx.createRadialGradient(0, 0, 0, 0, 0, rx)
  g.addColorStop(0, hexA(color, alpha))
  g.addColorStop(1, hexA(color, 0))
  ctx.fillStyle = g
  ctx.fillRect(-rx, -rx, rx * 2, rx * 2)
  ctx.restore()
}

function hexA(hex, alpha) {
  const n = parseInt(hex.slice(1), 16)
  return `rgba(${(n >> 16) & 255}, ${(n >> 8) & 255}, ${n & 255}, ${alpha})`
}

function circle(ctx, x, y, r, fill, stroke, strokeWidth = 0) {
  ctx.beginPath()
  ctx.arc(x, y, r, 0, Math.PI * 2)
  if (fill) { ctx.fillStyle = fill; ctx.fill() }
  if (stroke) { ctx.strokeStyle = stroke; ctx.lineWidth = strokeWidth; ctx.stroke() }
}

function pill(ctx, label, rightX, centerY, background, color) {
  const font = `700 30px ${MONO}`
  const w = measure(ctx, label, font) + 56
  const h = 80
  ctx.fillStyle = background
  roundRect(ctx, rightX - w, centerY - h / 2, w, h, 24)
  ctx.fill()
  text(ctx, label, rightX - w / 2, centerY + 11, { font, color, align: "center" })
  return w
}

function header(ctx, data, leftColor) {
  text(ctx, "21 DAYS TOGETHER", PAD_X, 96, { font: `700 24px ${MONO}`, color: leftColor, spacing: 4.8 })
  text(ctx, `DAY ${data.day} OF 21`, WIDTH - PAD_X, 96, { font: `700 24px ${MONO}`, color: DIM, spacing: 4.8, align: "right" })
}

// "Join me.": the orbit, the headline, the day's line, the dots, the handle.
function drawConnect(ctx, data) {
  ctx.fillStyle = GROUND
  ctx.fillRect(0, 0, WIDTH, HEIGHT)
  glow(ctx, WIDTH, 0, WIDTH * 0.75, HEIGHT * 0.5, GOLD, 0.32)
  glow(ctx, 0, HEIGHT, WIDTH * 0.75, HEIGHT * 0.5, "#28a069", 0.35)
  header(ctx, data, MINT)

  // The orbit: you in the middle, your people around you.
  const cx = WIDTH / 2, cy = 124 + 250
  ctx.save()
  ctx.setLineDash([10, 10])
  circle(ctx, cx, cy, 300, null, hexA(GOLD, 0.35), 3)
  ctx.restore()
  circle(ctx, cx, cy, 190, null, hexA(MINT, 0.25), 2)
  ctx.save()
  ctx.shadowColor = hexA(MINT, 0.6)
  ctx.shadowBlur = 100
  circle(ctx, cx, cy, 78, MINT)
  ctx.restore()
  text(ctx, "YOU", cx, cy + 14, { font: `900 40px ${HEAD}`, color: DEEP, align: "center" })
  const faces = [[-0.5, "#f59e0b", 52], [-0.1, "#38bdf8", 46], [0.32, "#f472b6", 50], [0.74, "#a78bfa", 48], [1.15, GOLD, 52]]
  faces.forEach(([turn, color, r]) => {
    const a = turn * Math.PI
    const x = cx + Math.cos(a) * 300, y = cy + Math.sin(a) * 300
    circle(ctx, x, y, r, color, GROUND, 6)
  })

  // A cool ice light from the left, under the glass.
  glow(ctx, 0, HEIGHT * 0.55, WIDTH * 0.6, HEIGHT * 0.3, "#9fdcff", 0.1)

  // Headline and the day's line, on a pane of frosted glass that also holds the dots.
  const gap = 8
  const maxW = WIDTH - PAD_X * 2
  const dot = (maxW - gap * 20) / 21
  const dotsY = HEIGHT - 210 - dot
  const footY = HEIGHT - 60 - 40
  glassPanel(ctx, PAD_X - 32, 636, WIDTH - (PAD_X - 32) * 2, dotsY + dot + 30 - 636, 40)
  glassPanel(ctx, PAD_X - 32, footY - 58, WIDTH - (PAD_X - 32) * 2, 116, 58, { rim: 0.24 })
  let y = 124 + 500 + 44 + 166
  text(ctx, "Join me.", PAD_X - 6, y, { font: `900 192px ${HEAD}`, color: INK, spacing: -9.6 })
  // Two lines at the design's size if it can, else three a little smaller.
  const words = data.line || data.share
  let line = fit(ctx, words, { weight: 800, family: HEAD, sizes: [60, 56, 52], maxWidth: maxW, maxLines: 2, spacing: -0.015 })
  if (line.lines.length > 2 || wrapLines(ctx, words, line.font, maxW).length > 2) {
    line = fit(ctx, words, { weight: 800, family: HEAD, sizes: [48, 44, 40, 36], maxWidth: maxW, maxLines: 3, spacing: -0.015 })
  }
  y += 28
  line.lines.forEach((l) => {
    y += line.size * 1.12
    text(ctx, l, PAD_X, y, { font: line.font, color: GOLD, spacing: -0.015 * line.size })
  })
  y += 20 + 34 * 1.4
  text(ctx, "21 days, one small thing a day.", PAD_X, y, { font: `500 34px ${HEAD}`, color: MUTED })

  // The 21 days: done ones filled, today in gold.
  const done = new Set((data.days || []).map(Number))
  for (let n = 1; n <= 21; n++) {
    const x = PAD_X + (n - 1) * (dot + gap) + dot / 2
    const fill = done.has(n) ? (n === Number(data.day) ? GOLD : MINT) : "rgba(255,255,255,0.18)"
    circle(ctx, x, dotsY + dot / 2, dot / 2, fill)
  }

  // Foot: @handle · #21DaysTogether, and the address.
  const handle = data.username ? `@${data.username} · ` : ""
  const hw = text(ctx, handle, PAD_X, footY + 12, { font: `700 34px ${HEAD}`, color: INK })
  text(ctx, data.tag || "#21DaysTogether", PAD_X + hw, footY + 12, { font: `700 34px ${HEAD}`, color: MINT })
  pill(ctx, "brethreign.com", WIDTH - PAD_X, footY, MINT, DEEP)
}

// Faith days: a sunrise over the horizon, "God first. Then the year.", the verse.
function drawFaith(ctx, data) {
  ctx.fillStyle = GROUND
  ctx.fillRect(0, 0, WIDTH, HEIGHT)
  glow(ctx, WIDTH / 2, 0, WIDTH * 0.6, HEIGHT * 0.45, GOLD, 0.45)
  header(ctx, data, GOLD)

  // The sun rising behind the horizon line.
  const top = 124 + 12, bandH = 450
  const horizon = top + bandH - 56
  ctx.save()
  ctx.beginPath()
  ctx.rect(0, top, WIDTH, horizon - top)
  ctx.clip()
  const sunY = top + bandH + 140 - 200
  const sun = ctx.createRadialGradient(WIDTH / 2, sunY, 0, WIDTH / 2, sunY, 200)
  sun.addColorStop(0, "#fff3da")
  sun.addColorStop(0.38, GOLD)
  sun.addColorStop(0.7, hexA(GOLD, 0))
  ctx.fillStyle = sun
  ctx.fillRect(0, top, WIDTH, bandH)
  ctx.restore()
  const line = ctx.createLinearGradient(0, 0, WIDTH, 0)
  line.addColorStop(0, hexA(GOLD, 0))
  line.addColorStop(0.5, GOLD)
  line.addColorStop(1, hexA(GOLD, 0))
  ctx.fillStyle = line
  ctx.fillRect(0, horizon - 2, WIDTH, 4)

  let y = top + bandH + 28
  text(ctx, data.date || "1 JANUARY 2027", PAD_X, y, { font: `700 28px ${MONO}`, color: MINT, spacing: 5 })
  y += 20 + 126
  text(ctx, "God first.", PAD_X - 4, y, { font: `900 140px ${HEAD}`, color: INK, spacing: -6.3 })
  y += 126
  text(ctx, "Then the year.", PAD_X - 4, y, { font: `900 140px ${HEAD}`, color: GOLD, spacing: -6.3 })
  const verse = fit(ctx, "“Commit thy works unto the LORD, and thy thoughts shall be established.”",
    { weight: 500, family: SERIF, sizes: [52, 48, 44], maxWidth: WIDTH - PAD_X * 2 - 24, maxLines: 3, italic: true })
  y += 52
  // The verse on frosted glass, and a glass strip along the foot.
  const verseH = verse.lines.length * verse.size * 1.25 + 30 + 34
  const footY = HEIGHT - 60 - 40
  glassPanel(ctx, PAD_X - 32, y - 2, WIDTH - (PAD_X - 32) * 2, verseH + 38, 40)
  glassPanel(ctx, PAD_X - 32, footY - 58, WIDTH - (PAD_X - 32) * 2, 116, 58, { rim: 0.24 })
  y += 12
  verse.lines.forEach((l) => {
    y += verse.size * 1.25
    text(ctx, l, PAD_X, y, { font: verse.font, color: "#f1f5f2" })
  })
  y += 30 + 34
  text(ctx, "PROVERBS 16:3", PAD_X, y, { font: `700 26px ${MONO}`, color: MINT, spacing: 3.6 })

  const lead = Number(data.day) === 1 ? "Start the 21 days with me" : "Do the 21 days with me"
  const handle = data.username ? ` · ` : ""
  const lw = text(ctx, lead + handle, PAD_X, footY + 12, { font: `700 34px ${HEAD}`, color: INK })
  if (data.username) text(ctx, `@${data.username}`, PAD_X + lw, footY + 12, { font: `700 34px ${HEAD}`, color: MINT })
  pill(ctx, "brethreign.com", WIDTH - PAD_X, footY, GOLD, "#1a160c")
}

// data: { day, faith, line, share, date, days, username, tag }
export function renderTogetherCard(data) {
  const canvas = document.createElement("canvas")
  canvas.width = WIDTH
  canvas.height = HEIGHT
  const ctx = canvas.getContext("2d")
  if (data.faith) drawFaith(ctx, data)
  else drawConnect(ctx, data)
  return canvas
}
