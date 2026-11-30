import { Controller } from "@hotwired/stimulus"

// /admin/trailer: tick the cards, choose light or dark, make the video, then
// download it or share it straight to an app.
export default class extends Controller {
  static targets = ["data", "theme", "make", "progress", "bar", "status", "result", "video", "download", "share"]

  connect() {
    this.payload = JSON.parse(this.dataTarget.textContent)
    this.updateCount()
  }

  disconnect() {
    this.controller?.abort()
    if (this.url) URL.revokeObjectURL(this.url)
  }

  chosen() {
    const ids = [...this.element.querySelectorAll("input[name='slide']:checked")].map(i => i.value)
    return this.payload.slides.filter(s => ids.includes(s.id))
  }

  updateCount() {
    const n = this.chosen().length
    const seconds = Math.round(2.4 + n * 3.2 + 3.4)
    this.makeTarget.textContent = n ? `Make the video (${n} cards, about ${seconds}s)` : "Tick at least one card"
    this.makeTarget.disabled = n === 0
  }

  async make() {
    const slides = this.chosen()
    if (!slides.length) return
    this.controller?.abort()
    this.controller = new AbortController()
    this.makeTarget.disabled = true
    this.progressTarget.hidden = false
    this.resultTarget.hidden = true
    this.statusTarget.textContent = "Preparing the cards…"
    try {
      const { makeTodayTrailer } = await import("../share/today_trailer")
      const result = await makeTodayTrailer(this.payload, slides, {
        theme: this.themeTarget.value,
        signal: this.controller.signal,
        onProgress: (p) => {
          this.barTarget.style.width = `${Math.round(p * 100)}%`
          this.statusTarget.textContent = `Making the video… ${Math.round(p * 100)}%`
        }
      })
      if (this.url) URL.revokeObjectURL(this.url)
      this.url = URL.createObjectURL(result.blob)
      this.file = new File([result.blob], `brethreign-today-${new Date().toISOString().slice(0, 10)}.${result.ext}`, { type: result.type })
      this.videoTarget.src = this.url
      this.downloadTarget.href = this.url
      this.downloadTarget.download = this.file.name
      this.shareTarget.hidden = !(navigator.canShare && navigator.canShare({ files: [this.file] }))
      this.resultTarget.hidden = false
      this.statusTarget.textContent = `Ready: ${Math.round(result.duration)} seconds, ${result.ext.toUpperCase()}.`
    } catch (error) {
      this.statusTarget.textContent = error?.name === "AbortError" ? "Stopped." : `Couldn't make the video: ${error?.message || error}`
    } finally {
      this.makeTarget.disabled = false
      this.updateCount()
    }
  }

  async share() {
    try {
      await navigator.share({ files: [this.file], title: "Today on Brethreign", text: "Join the conversation on Brethreign · brethreign.com" })
    } catch (error) {
      if (error?.name !== "AbortError") this.statusTarget.textContent = "Sharing didn't work here. Download the video instead."
    }
  }
}
