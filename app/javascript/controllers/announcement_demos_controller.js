import { Controller } from "@hotwired/stimulus"

// Admin "New announcement": shows which slide each chosen demo video (and
// poster) will go on, the same way Announcement#slides and #demo_for pair
// them: the Nth video goes on the Nth slide marked [[demo]], [[demo:N]]
// picks one by number.
const MARKERS = /\s*\[\[([a-z_]+)(?::(\d+))?\]\]\s*$/
const EMOJI_START = /^\p{Extended_Pictographic}(?:\uFE0F|\u200D\p{Extended_Pictographic})*\s*/u

export default class extends Controller {
  static targets = ["body", "demos", "posters", "map"]

  connect() { this.refresh() }

  refresh() {
    const videos = [...(this.demosTarget.files || [])].map((file) => file.name)
    const posters = [...(this.postersTarget.files || [])].map((file) => file.name)
    const rows = this.slides().filter((slide) => slide.demo).map((slide) => {
      const video = videos[slide.demo - 1]
      const poster = posters[slide.demo - 1]
      const what = video ? `${video}${poster ? `, poster ${poster}` : ", no poster"}` : "no video chosen yet"
      return { text: `Slide ${slide.number} "${slide.title}": demo ${slide.demo}, ${what}`, missing: !video }
    })
    const used = new Set(this.slides().map((slide) => slide.demo).filter(Boolean))
    videos.forEach((name, i) => {
      if (!used.has(i + 1)) rows.push({ text: `${name} is not on any slide (mark one with [[demo]])`, missing: true })
    })
    this.mapTarget.replaceChildren(...rows.map(({ text, missing }) => {
      const item = document.createElement("li")
      item.textContent = text
      item.className = missing ? "text-[var(--fc-muted)]" : "font-bold text-[var(--fc-ink)]"
      return item
    }))
  }

  slides() {
    let next = 0
    return this.bodyTarget.value.split("\n").map((line) => line.trim()).filter(Boolean).map((line, i) => {
      const markers = []
      let match
      while ((match = line.match(MARKERS))) {
        markers.unshift(match)
        line = line.replace(MARKERS, "")
      }
      const demo = markers.find((m) => m[1] === "demo")
      const title = line.replace(/^[-*•]\s+/, "").replace(EMOJI_START, "").split(/\s+[—–-]\s+|:\s+/)[0].trim()
      return { number: i + 1, title, demo: demo ? (demo[2] ? Number(demo[2]) : ++next) : null }
    })
  }
}
