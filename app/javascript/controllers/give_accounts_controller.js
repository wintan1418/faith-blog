import { Controller } from "@hotwired/stimulus"

// /give: the currency tabs (Naira, Dollars, Pounds, Euros) over the bank accounts.
export default class extends Controller {
  static targets = ["tab", "panel"]

  select(event) {
    const id = event.currentTarget.dataset.account
    this.tabTargets.forEach(tab => {
      const on = tab.dataset.account === id
      tab.setAttribute("aria-selected", on)
      tab.tabIndex = on ? 0 : -1
    })
    this.panelTargets.forEach(panel => { panel.hidden = panel.dataset.account !== id })
  }

  // Left and right arrows move between tabs, as with any tab list.
  key(event) {
    if (!["ArrowLeft", "ArrowRight"].includes(event.key)) return
    const tabs = this.tabTargets
    const i = tabs.indexOf(event.currentTarget)
    const next = tabs[(i + (event.key === "ArrowRight" ? 1 : -1) + tabs.length) % tabs.length]
    next.focus()
    next.click()
  }
}
