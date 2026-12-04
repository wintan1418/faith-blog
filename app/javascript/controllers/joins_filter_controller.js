import { Controller } from "@hotwired/stimulus"

// Admin → Where members join from: search as you type, filter by country,
// source, platform or first page (the dropdowns or by clicking a bar), and
// sort the members table. All in the browser: the page already has the rows.
export default class extends Controller {
  static targets = ["query", "select", "row", "body", "count", "empty", "clear", "bar"]

  connect() {
    this.filters = {} // key -> value
    this.sortKey = "joined"
    this.sortDir = -1
  }

  apply() {
    this.selectTargets.forEach((s) => {
      if (s.value) this.filters[s.dataset.key] = s.value
      else delete this.filters[s.dataset.key]
    })
    this.render()
  }

  // A bar in a breakdown card: filter by it, or unfilter on a second click.
  pick(event) {
    const { key, value } = event.currentTarget.dataset
    if (this.filters[key] === value) delete this.filters[key]
    else this.filters[key] = value
    this.selectTargets.forEach((s) => {
      if (s.dataset.key === key) s.value = this.filters[key] && [...s.options].some((o) => o.value === value) ? this.filters[key] : ""
    })
    this.render()
    this.element.querySelector(".jn-members")?.scrollIntoView({ behavior: "smooth", block: "start" })
  }

  clearQuery() {
    this.queryTarget.value = ""
    this.render()
  }

  reset() {
    this.filters = {}
    this.queryTarget.value = ""
    this.selectTargets.forEach((s) => { s.value = "" })
    this.render()
  }

  sort(event) {
    const key = event.currentTarget.dataset.sort
    this.sortDir = this.sortKey === key ? -this.sortDir : (key === "joined" ? -1 : 1)
    this.sortKey = key
    this.element.querySelectorAll("th button").forEach((b) => {
      const on = b.dataset.sort === key
      b.classList.toggle("is-sorted", on)
      if (on) b.setAttribute("aria-sort", this.sortDir === 1 ? "ascending" : "descending")
      else b.removeAttribute("aria-sort")
    })
    const rows = [...this.rowTargets].sort((a, b) => {
      const x = key === "joined" ? Number(a.dataset.joined) : (a.dataset[key] || "").toLowerCase()
      const y = key === "joined" ? Number(b.dataset.joined) : (b.dataset[key] || "").toLowerCase()
      return x < y ? -this.sortDir : x > y ? this.sortDir : 0
    })
    rows.forEach((r) => this.bodyTarget.appendChild(r))
  }

  render() {
    const words = this.queryTarget.value.toLowerCase().trim().split(/\s+/).filter(Boolean)
    let shown = 0
    this.rowTargets.forEach((row) => {
      const matchesFilters = Object.entries(this.filters).every(([k, v]) => row.dataset[k] === v)
      const matchesWords = words.every((w) => row.dataset.search.includes(w))
      const visible = matchesFilters && matchesWords
      row.hidden = !visible
      if (visible) shown += 1
    })
    const total = this.rowTargets.length
    this.countTarget.textContent = shown === total ? `Showing all ${total}` : `Showing ${shown} of ${total}`
    this.emptyTarget.hidden = shown > 0
    this.clearTarget.hidden = Object.keys(this.filters).length === 0 && words.length === 0
    this.barTargets.forEach((b) => {
      const on = this.filters[b.dataset.key] === b.dataset.value
      b.classList.toggle("is-on", on)
      b.setAttribute("aria-pressed", on ? "true" : "false")
    })
  }
}
