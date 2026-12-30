import { Controller } from "@hotwired/stimulus"

// Community poster: "Download as image". Redraws the poster (title, QR code,
// link) on a canvas at A4 proportions and saves it as a PNG, for sharing on
// phones where printing isn't handy.
export default class extends Controller {
  static targets = ["sheet", "button"]
  static values = { name: String }

  connect() {
    if (this.hasButtonTarget && document.createElement("canvas").toBlob) this.buttonTarget.hidden = false
  }

  print() {
    window.print()
  }

  async download() {
    const sheet = this.sheetTarget
    const W = 1240, H = 1754 // A4 at 150 dpi
    const canvas = document.createElement("canvas")
    canvas.width = W; canvas.height = H
    const ctx = canvas.getContext("2d")
    await document.fonts?.ready
    ctx.fillStyle = "#fbf7ec"; ctx.fillRect(0, 0, W, H)
    ctx.textAlign = "center"
    const text = (sel) => sheet.querySelector(sel)?.textContent.trim() || ""

    // Type pill
    const kind = text(".kind").toUpperCase()
    ctx.font = "800 34px Sora, sans-serif"
    const kw = ctx.measureText(kind).width + 70
    ctx.fillStyle = "#0d6a4b"; this.round(ctx, (W - kw) / 2, 150, kw, 66, 33); ctx.fill()
    ctx.fillStyle = "#fff"; ctx.fillText(kind, W / 2, 196)

    // Title (wrapped)
    ctx.fillStyle = "#07120d"; ctx.font = "700 104px Fraunces, Georgia, serif"
    let y = this.wrap(ctx, text("h1"), W / 2, 340, W - 200, 112)

    // Description
    const desc = text(".desc")
    if (desc) { ctx.fillStyle = "#2b3832"; ctx.font = "500 40px Sora, sans-serif"; y = this.wrap(ctx, desc, W / 2, y + 40, W - 320, 54) }

    // QR code (the SVG already on the page)
    const svg = sheet.querySelector(".qr svg")
    const size = 640, qx = (W - size) / 2, qy = Math.max(y + 50, 640)
    ctx.fillStyle = "#fff"; this.round(ctx, qx - 40, qy - 40, size + 80, size + 80, 44); ctx.fill()
    ctx.lineWidth = 14; ctx.strokeStyle = "#07120d"; ctx.stroke()
    if (svg) {
      const img = new Image()
      const url = URL.createObjectURL(new Blob([new XMLSerializer().serializeToString(svg)], { type: "image/svg+xml" }))
      await new Promise((ok) => { img.onload = ok; img.onerror = ok; img.src = url })
      ctx.drawImage(img, qx, qy, size, size)
      URL.revokeObjectURL(url)
    }

    // Call to action, link, brand
    ctx.fillStyle = "#07120d"; ctx.font = "800 72px Sora, sans-serif"; ctx.fillText(text(".scan"), W / 2, qy + size + 150)
    ctx.fillStyle = "#0d6a4b"; ctx.font = "700 40px Sora, sans-serif"; ctx.fillText(text(".link"), W / 2, qy + size + 220)
    ctx.fillStyle = "#0d6a4b"; ctx.font = "800 38px Sora, sans-serif"; ctx.fillText("brethreign", W / 2, H - 90)

    canvas.toBlob((blob) => {
      if (!blob) return
      const a = document.createElement("a")
      a.href = URL.createObjectURL(blob)
      a.download = this.nameValue || "community-poster.png"
      document.body.appendChild(a); a.click(); a.remove()
      setTimeout(() => URL.revokeObjectURL(a.href), 2000)
    }, "image/png")
  }

  wrap(ctx, str, x, y, maxW, lh) {
    const words = str.split(/\s+/); let line = ""
    for (const w of words) {
      const test = line ? `${line} ${w}` : w
      if (ctx.measureText(test).width > maxW && line) { ctx.fillText(line, x, y); y += lh; line = w } else { line = test }
    }
    if (line) { ctx.fillText(line, x, y); y += lh }
    return y
  }

  round(ctx, x, y, w, h, r) {
    ctx.beginPath(); ctx.moveTo(x + r, y); ctx.arcTo(x + w, y, x + w, y + h, r); ctx.arcTo(x + w, y + h, x, y + h, r)
    ctx.arcTo(x, y + h, x, y, r); ctx.arcTo(x, y, x + w, y, r); ctx.closePath()
  }
}
