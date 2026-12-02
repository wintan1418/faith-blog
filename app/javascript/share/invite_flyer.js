// "Share the news": the Google Play launch flyer, made personal. The design
// is a ready picture (public/share/android/invite-base-*.jpg); the member's
// band is drawn over the bottom: "<name> invites you", their invite link,
// the download link and a QR code that joins Brethreign through them.
// Story (1080x1920) or Square (1080x1080), shared through the same sheet as
// the other cards. Loaded on demand.

import { FORMATS, STACK, roundRect, drawQR, loadImage } from "./card_renderer"
import { CardSheet } from "./celebration_card"

const EVERGREEN = "#0b2a1e"
const PINE = "#0d6a4b"
const GOLD = "#8a5a12"
const BASES = { story: "/share/android/invite-base-story.jpg", square: "/share/android/invite-base-square.jpg" }

function fitFont(ctx, text, weight, size, maxWidth, min = 18) {
  let s = size
  ctx.font = `${weight} ${s}px ${STACK}`
  while (s > min && ctx.measureText(text).width > maxWidth) { s -= 2; ctx.font = `${weight} ${s}px ${STACK}` }
  return s
}

// data: { name, username, link, qr, images: { story, square } }
export function renderInviteFlyer(data, { format = "story" } = {}) {
  const f = format === "square" ? FORMATS.square : FORMATS.story
  const story = format !== "square"
  const canvas = document.createElement("canvas")
  canvas.width = f.width
  canvas.height = f.height
  const ctx = canvas.getContext("2d")
  const base = data.images?.[story ? "story" : "square"]
  if (base) ctx.drawImage(base, 0, 0, f.width, f.height)
  else { ctx.fillStyle = EVERGREEN; ctx.fillRect(0, 0, f.width, f.height) }

  // The member's band.
  const m = story ? 64 : 48
  const h = story ? 380 : 250
  const x = m, y = f.height - h - m, w = f.width - m * 2
  ctx.save()
  ctx.shadowColor = "rgba(0,0,0,0.35)"
  ctx.shadowBlur = 40
  ctx.shadowOffsetY = 14
  ctx.fillStyle = "#fffdf7"
  roundRect(ctx, x, y, w, h, story ? 40 : 30)
  ctx.fill()
  ctx.restore()

  const qr = story ? 300 : 190
  const pad = story ? 40 : 30
  if (data.qr?.length) drawQR(ctx, data.qr, x + w - pad - qr, y + (h - qr) / 2, qr, EVERGREEN)
  const tx = x + pad, tw = w - pad * 3 - qr
  const name = (data.name || data.username || "A friend").split(" ")[0]

  // Avatar circle with the initial.
  const av = story ? 84 : 60
  ctx.fillStyle = PINE
  ctx.beginPath(); ctx.arc(tx + av / 2, y + pad + av / 2, av / 2, 0, Math.PI * 2); ctx.fill()
  ctx.fillStyle = "#fffdf7"
  ctx.font = `800 ${Math.round(av * 0.48)}px ${STACK}`
  ctx.textAlign = "center"; ctx.textBaseline = "middle"
  ctx.fillText(name.charAt(0).toUpperCase(), tx + av / 2, y + pad + av / 2 + 2)
  ctx.textAlign = "left"; ctx.textBaseline = "alphabetic"

  const lx = tx + av + (story ? 20 : 14)
  ctx.fillStyle = EVERGREEN
  fitFont(ctx, `${name} invites you`, 900, story ? 46 : 32, tw - av - 20)
  ctx.fillText(`${name} invites you`, lx, y + pad + av * 0.62)

  let ly = y + pad + av + (story ? 52 : 36)
  ctx.fillStyle = "#4a5a53"
  ctx.font = `600 ${story ? 28 : 20}px ${STACK}`
  ctx.fillText("Scan to join free, or open:", tx, ly)
  ly += story ? 46 : 32
  ctx.fillStyle = PINE
  const shortLink = String(data.link || "").replace(/^https?:\/\//, "").replace(/\?.*$/, "")
  fitFont(ctx, shortLink, 800, story ? 32 : 22, tw)
  ctx.fillText(shortLink, tx, ly)
  ly += story ? 62 : 40
  ctx.fillStyle = GOLD
  fitFont(ctx, "📲 Get the app: brethreign.com/download", 800, story ? 30 : 21, tw)
  ctx.fillText("📲 Get the app: brethreign.com/download", tx, ly)
  return canvas
}

const INVITE = {
  render: (data, opts) => renderInviteFlyer(data, opts),
  title: "Share the news",
  sub: "Your own flyer: anyone who scans it joins Brethreign as your invite.",
  label: () => "Brethreign is on Android and iPhone, personal invite flyer",
  file: (data, format) => `brethreign-invite-${data.username}-${format}.png`,
  testid: "invite-flyer",
  sheetClass: "cel-card-sheet adv-card-sheet"
}

export async function openInviteFlyer(data) {
  const [story, square] = await Promise.all(Object.values(BASES).map(src => loadImage(src).catch(() => null)))
  const sheet = new CardSheet({ ...data, images: { story, square } }, INVITE)
  sheet.open()
  return sheet
}
