import { Controller } from "@hotwired/stimulus"

// /give: the tabs (Venmo, Dollars, Euros, Pounds, Naira) over the ways to give.
export default class extends Controller {
  static targets = ["tab", "panel", "via", "currency"]

  // Which currency each tab sends in, to pre-fill "I've sent it".
  static CURRENCY = { venmo: "USD", cashapp: "USD", usd: "USD", eur: "EUR", gbp: "GBP", ngn: "NGN" }

  select(event) {
    const id = event.currentTarget.dataset.account
    if (this.hasViaTarget) this.viaTarget.value = id
    if (this.hasCurrencyTarget && this.constructor.CURRENCY[id]) this.currencyTarget.value = this.constructor.CURRENCY[id]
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
