import { Controller } from "@hotwired/stimulus"

// "Make your feed yours": the sheet behind the feed's tune button.
// Everything ticks every category, Just people ticks only People, and ticking
// tiles by hand switches to My mix. The Save button counts what's picked and
// can't be pressed with nothing picked.
export default class extends Controller {
  static targets = ["dialog", "mode", "tile", "save", "chips"]
  static values = { auto: Boolean }

  connect() {
    this.refresh()
    // /feed?pick=1 (the "What's new" button) opens the sheet, once: the
    // marker is dropped from the address so Back or a reload doesn't reopen it.
    const url = new URL(window.location.href)
    if (url.searchParams.has("pick") && this.hasDialogTarget) {
      url.searchParams.delete("pick")
      window.history.replaceState(window.history.state, "", url)
      this.open()
    }
    // A new member's first feed: the picker opens by itself, once (the server decides).
    if (this.autoValue && this.hasDialogTarget) this.open()
    // Keep the open chip in view when the row scrolls. Measured once the new
    // page is in: measuring during connect made the browser lay out the whole
    // feed mid-render, on every visit.
    this.frame = requestAnimationFrame(() => this.centreActiveChip())
  }

  disconnect() {
    cancelAnimationFrame(this.frame)
  }

  centreActiveChip() {
    const active = this.hasChipsTarget && this.chipsTarget.querySelector(".is-active")
    if (active && this.chipsTarget.scrollWidth > this.chipsTarget.clientWidth) {
      // Where the chip sits inside the row (offsetLeft would be measured from the page column).
      const left = active.getBoundingClientRect().left - this.chipsTarget.getBoundingClientRect().left + this.chipsTarget.scrollLeft
      this.chipsTarget.scrollLeft = Math.max(0, left - (this.chipsTarget.clientWidth - active.offsetWidth) / 2)
    }
  }

  open() {
    if (!this.dialogTarget.open) this.dialogTarget.showModal()
  }

  close() {
    if (this.dialogTarget.open) this.dialogTarget.close()
  }

  // A click on the dimmed area outside the sheet closes it.
  backdrop(event) {
    if (event.target === this.dialogTarget) this.close()
  }

  modeChanged(event) {
    const mode = event.target.value
    if (mode === "everything") this.tileTargets.forEach((tile) => { tile.checked = true })
    if (mode === "people") this.tileTargets.forEach((tile) => { tile.checked = tile.value === "people" })
    this.refresh()
  }

  tileChanged() {
    const picked = this.tileTargets.filter((tile) => tile.checked)
    let mode = "mix"
    if (picked.length === this.tileTargets.length) mode = "everything"
    else if (picked.length === 1 && picked[0].value === "people") mode = "people"
    this.modeTargets.forEach((radio) => { radio.checked = radio.value === mode })
    this.refresh()
  }

  refresh() {
    if (!this.hasSaveTarget) return
    const picked = this.tileTargets.filter((tile) => tile.checked).length
    this.saveTarget.disabled = picked === 0
    this.saveTarget.textContent = picked === 0 ? "Pick at least one"
      : picked === this.tileTargets.length ? "Show my feed · everything"
      : `Show my feed · ${picked} picked`
  }
}
