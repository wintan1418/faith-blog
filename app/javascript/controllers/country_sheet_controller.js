import { Controller } from "@hotwired/stimulus"

// The "More" sheet on People: every country, with a search box.
export default class extends Controller {
  static targets = ["dialog", "search", "item", "none"]

  open() {
    this.dialogTarget.showModal()
    this.searchTarget.value = ""
    this.filter()
    this.searchTarget.focus()
  }

  close() {
    this.dialogTarget.close()
  }

  // A tap on the dimmed area around the sheet closes it.
  backdrop(event) {
    if (event.target === this.dialogTarget) this.close()
  }

  filter() {
    const term = this.searchTarget.value.normalize("NFD").replace(/[̀-ͯ]/g, "").trim().toLowerCase()
    let shown = 0
    this.itemTargets.forEach((item) => {
      const match = !term || item.dataset.name.includes(term)
      item.hidden = !match
      if (match) shown += 1
    })
    this.noneTarget.hidden = shown > 0
  }
}
