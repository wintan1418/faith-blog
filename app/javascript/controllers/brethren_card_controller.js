import { Controller } from "@hotwired/stimulus"

// The Brethren Card on /in/username: turn it over to the QR side, open the
// QR full screen on a white plate, and a gentle tilt with a light sweep under
// a mouse. The tilt writes three CSS variables once per frame at most and is
// off for touch and for people who ask for less motion.
export default class extends Controller {
  static targets = ["flip", "flipButton", "qr"]

  connect() {
    this.calm = window.matchMedia("(prefers-reduced-motion: reduce)").matches
    this.frame = null
  }

  disconnect() {
    if (this.frame) cancelAnimationFrame(this.frame)
  }

  flip() {
    const flipped = this.flipTarget.classList.toggle("is-flipped")
    this.flipTarget.querySelectorAll(".bc-face").forEach((face) => {
      const front = face.classList.contains("bc-face--front")
      face.setAttribute("aria-hidden", String(front === flipped))
    })
    if (this.hasFlipButtonTarget) this.flipButtonTarget.setAttribute("aria-pressed", String(flipped))
  }

  showQr() {
    if (!this.hasQrTarget) return
    if (typeof this.qrTarget.showModal === "function") this.qrTarget.showModal()
    else this.qrTarget.setAttribute("open", "")
  }

  hideQr() {
    if (!this.hasQrTarget) return
    if (typeof this.qrTarget.close === "function") this.qrTarget.close()
    else this.qrTarget.removeAttribute("open")
  }

  tilt(event) {
    if (this.calm || event.pointerType !== "mouse") return
    const box = this.flipTarget.getBoundingClientRect()
    const x = (event.clientX - box.left) / box.width - 0.5
    const y = (event.clientY - box.top) / box.height - 0.5
    if (this.frame) return
    this.frame = requestAnimationFrame(() => {
      this.frame = null
      const style = this.flipTarget.style
      style.setProperty("--bc-rx", `${(x * 8).toFixed(2)}deg`)
      style.setProperty("--bc-ry", `${(-y * 8).toFixed(2)}deg`)
      style.setProperty("--bc-sx", `${(50 - x * 120).toFixed(1)}%`)
    })
  }

  rest() {
    if (this.frame) cancelAnimationFrame(this.frame)
    this.frame = null
    const style = this.flipTarget.style
    style.removeProperty("--bc-rx")
    style.removeProperty("--bc-ry")
    style.removeProperty("--bc-sx")
  }
}
