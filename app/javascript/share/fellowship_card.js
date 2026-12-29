// Fellowship: the card two players share at the end, a 1080x1350 picture.
// The end screen's card, drawn bigger: the date, both faces, "3 passages.
// One table.", each passage with its line, and how many they saw the same.
// Always dark: it's a picture. Loaded on demand.

import { roundRect } from "./card_renderer"

export const WIDTH = 1080
export const HEIGHT = 1350

const GROUND = "#050d09"
const CARD = "#0b1d14"
const GOLD = "#f4b740"
const MINT = "#3ddc97"
const INK = "#eef5f1"
const CREAM = "#fff3da"
const MUTED = "#a9bdb4"
const DEEP = "#062016"
const BROWN = "#2a1a00"
const HEAD = `"Inter Tight", Inter, system-ui, -apple-system, "Segoe UI", Roboto, Arial, sans-serif`
const MONO = `"JetBrains Mono", ui-monospace, Menlo, Consolas, monospace`
const SERIF = `Newsreader, Georgia, "Times New Roman", serif`
const PAD = 96

export async function loadCardFonts() {
  const fonts = document.fonts
  if (!fonts?.load) return
  await Promise.all(["900 96px 'Inter Tight'", "700 24px 'JetBrains Mono'", "italic 500 48px Newsreader"]
    .map((f) => fonts.load(f).catch(() => null)))
}

function text(ctx, value, x, y, { font, color, spacing = 0, align = "left" }) {
  ctx.save()
  if ("letterSpacing" in ctx) ctx.letterSpacing = `${spacing}px`
  ctx.font = font
  ctx.fillStyle = color
  ctx.textAlign = align
  ctx.fillText(value, x, y)
  ctx.restore()
}

function wrap(ctx, value, font, maxWidth) {
  ctx.save()
  ctx.font = font
  const lines = []
  let line = ""
  for (const word of `${value || ""}`.split(/\s+/).filter(Boolean)) {
    const next = line ? `${line} ${word}` : word
    if (line && ctx.measureText(next).width > maxWidth) {
      lines.push(line)
      line = word
    } else {
      line = next
    }
  }
  if (line) lines.push(line)
  ctx.restore()
  return lines
}

function glow(ctx, x, y, r, color, alpha) {
  const g = ctx.createRadialGradient(x, y, 0, x, y, r)
  const n = parseInt(color.slice(1), 16)
  const rgb = `${(n >> 16) & 255}, ${(n >> 8) & 255}, ${n & 255}`
  g.addColorStop(0, `rgba(${rgb}, ${alpha})`)
  g.addColorStop(1, `rgba(${rgb}, 0)`)
  ctx.fillStyle = g
  ctx.fillRect(0, 0, WIDTH, HEIGHT)
}

function face(ctx, x, y, r, fill, ink, letter) {
  ctx.beginPath()
  ctx.arc(x, y, r, 0, Math.PI * 2)
  ctx.fillStyle = fill
  ctx.fill()
  ctx.lineWidth = 6
  ctx.strokeStyle = CARD
  ctx.stroke()
  text(ctx, letter, x, y + r * 0.36, { font: `900 ${Math.round(r * 0.95)}px ${HEAD}`, color: ink, align: "center" })
}

// data: { date, me, other, count, rows: [{ reference, takeaway }], stats }
export function renderFellowshipCard(data) {
  const canvas = document.createElement("canvas")
  canvas.width = WIDTH
  canvas.height = HEIGHT
  const ctx = canvas.getContext("2d")

  ctx.fillStyle = GROUND
  ctx.fillRect(0, 0, WIDTH, HEIGHT)
  glow(ctx, WIDTH / 2, 260, 760, GOLD, 0.26)
  glow(ctx, WIDTH, HEIGHT, 700, MINT, 0.14)

  // The card, tilted a little like on the screen.
  const x = 64, y = 120, w = WIDTH - 128, h = HEIGHT - 240
  ctx.save()
  ctx.translate(WIDTH / 2, HEIGHT / 2)
  ctx.rotate(-1.5 * Math.PI / 180)
  ctx.translate(-WIDTH / 2, -HEIGHT / 2)
  ctx.shadowColor = "rgba(0, 0, 0, 0.5)"
  ctx.shadowBlur = 80
  ctx.shadowOffsetY = 30
  const fill = ctx.createLinearGradient(x, y, x + w, y + h)
  fill.addColorStop(0, "#10261b")
  fill.addColorStop(1, "#07120c")
  ctx.fillStyle = fill
  roundRect(ctx, x, y, w, h, 56)
  ctx.fill()
  ctx.shadowColor = "transparent"
  ctx.lineWidth = 3
  ctx.strokeStyle = "rgba(244, 183, 64, 0.5)"
  roundRect(ctx, x, y, w, h, 56)
  ctx.stroke()

  const left = x + PAD - 32
  text(ctx, `FELLOWSHIP · ${data.date}`, left, y + 110, { font: `700 28px ${MONO}`, color: GOLD, spacing: 5.6 })
  face(ctx, x + w - 150, y + 100, 44, MINT, DEEP, data.me)
  face(ctx, x + w - 92, y + 100, 44, GOLD, BROWN, data.other)

  let top = y + 290
  text(ctx, data.count, left, top, { font: `900 116px ${HEAD}`, color: INK, spacing: -4 })
  top += 118
  text(ctx, "One table.", left, top, { font: `900 116px ${HEAD}`, color: GOLD, spacing: -4 })

  top += 110
  const maxW = w - (PAD - 32) * 2
  for (const row of data.rows.slice(0, 3)) {
    text(ctx, row.reference.toUpperCase(), left, top, { font: `700 28px ${MONO}`, color: MUTED, spacing: 3.4 })
    const font = `italic 500 50px ${SERIF}`
    const lines = wrap(ctx, row.takeaway, font, maxW).slice(0, 2)
    lines.forEach((line, i) => text(ctx, line, left, top + 62 + i * 60, { font, color: CREAM }))
    top += 62 + lines.length * 60 + 44
  }

  text(ctx, data.stats.toUpperCase(), left, y + h - 70, { font: `700 26px ${MONO}`, color: MINT, spacing: 2.6 })
  ctx.restore()
  return canvas
}
