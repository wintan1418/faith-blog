import { Controller } from "@hotwired/stimulus"

// The People globe (users/_globe): turns the dots and the grid lines with a
// simple orthographic projection, slowly on its own and by dragging. Dots
// on the far side are hidden and left out of the tab order. With reduced
// motion it only moves when dragged. The server already placed the dots,
// so this is only movement.
const RAD = Math.PI / 180
const SPEED = 4 // degrees a second
const NS = "http://www.w3.org/2000/svg"

export default class extends Controller {
  static targets = ["pin", "grid"]
  static values = { facing: Number, tilt: { type: Number, default: 15 } }

  connect() {
    this.lon = this.facingValue
    this.still = window.matchMedia("(prefers-reduced-motion: reduce)").matches
    this.paused = false
    this.buildGrid()
    this.draw()
    if (!this.still) this.frame = requestAnimationFrame(this.tick)
  }

  disconnect() {
    cancelAnimationFrame(this.frame)
  }

  tick = (now) => {
    if (this.last && !this.paused && !this.dragging) {
      this.lon = (this.lon + (now - this.last) / 1000 * SPEED) % 360
      this.draw()
    }
    this.last = now
    this.frame = requestAnimationFrame(this.tick)
  }

  pause() { this.paused = true }
  resume() { this.paused = false }

  grab(event) {
    this.dragging = { x: event.clientX, lon: this.lon, moved: false }
  }

  drag(event) {
    if (!this.dragging) return
    const dx = event.clientX - this.dragging.x
    if (Math.abs(dx) > 4) {
      this.dragging.moved = true
      this.element.setPointerCapture?.(event.pointerId)
    }
    const width = this.element.getBoundingClientRect().width || 200
    this.lon = this.dragging.lon - dx / width * 180
    this.draw()
  }

  release(event) {
    // A drag is not a tap: don't open the country under the finger.
    if (this.dragging?.moved) {
      const swallow = (e) => { e.preventDefault(); e.stopPropagation() }
      this.element.addEventListener("click", swallow, { capture: true, once: true })
      setTimeout(() => this.element.removeEventListener("click", swallow, { capture: true }), 0)
    }
    this.element.releasePointerCapture?.(event.pointerId)
    this.dragging = null
  }

  project(lat, lon) {
    const phi = lat * RAD
    const lam = (lon - this.lon) * RAD
    const phi0 = this.tiltValue * RAD
    const x = Math.cos(phi) * Math.sin(lam)
    const y = Math.cos(phi0) * Math.sin(phi) - Math.sin(phi0) * Math.cos(phi) * Math.cos(lam)
    const front = Math.sin(phi0) * Math.sin(phi) + Math.cos(phi0) * Math.cos(phi) * Math.cos(lam) > 0
    return [x, -y, front]
  }

  draw() {
    this.pinTargets.forEach((pin) => {
      const [x, y, front] = this.project(+pin.dataset.lat, +pin.dataset.lon)
      pin.setAttribute("transform", `translate(${x.toFixed(4)} ${y.toFixed(4)})`)
      if (front) {
        pin.removeAttribute("visibility")
        pin.removeAttribute("tabindex")
      } else {
        pin.setAttribute("visibility", "hidden")
        pin.setAttribute("tabindex", "-1")
      }
    })
    this.drawGrid()
  }

  // Meridians every 30 degrees and parallels every 30 degrees, as paths.
  buildGrid() {
    if (!this.hasGridTarget) return
    this.lines = []
    for (let lon = 0; lon < 360; lon += 30) {
      this.lines.push(Array.from({ length: 37 }, (_, i) => [-90 + i * 5, lon]))
    }
    for (let lat = -60; lat <= 60; lat += 30) {
      this.lines.push(Array.from({ length: 73 }, (_, i) => [lat, i * 5]))
    }
    this.paths = this.lines.map(() => {
      const path = document.createElementNS(NS, "path")
      this.gridTarget.appendChild(path)
      return path
    })
  }

  drawGrid() {
    if (!this.paths) return
    this.lines.forEach((line, i) => {
      let d = ""
      let pen = false
      line.forEach(([lat, lon]) => {
        const [x, y, front] = this.project(lat, lon)
        if (front) {
          d += `${pen ? "L" : "M"}${x.toFixed(3)} ${y.toFixed(3)}`
          pen = true
        } else {
          pen = false
        }
      })
      this.paths[i].setAttribute("d", d)
    })
  }
}
