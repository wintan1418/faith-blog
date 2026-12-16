import { Controller } from "@hotwired/stimulus"

// The @ and # pickers in a community editor. Typing @ lists the members of
// this community, typing # lists its channels; the list narrows as you type,
// arrow keys move through it, Enter or Tab (or a tap) puts the choice in, and
// Escape closes it. The lists come from the page, so nothing is fetched:
// one JSON block (#community-mention-data) that every box on the page shares.
export default class extends Controller {
  static targets = ["input", "menu"]

  get lists() {
    if (!this._lists) {
      try {
        this._lists = JSON.parse(document.getElementById("community-mention-data")?.textContent || "{}")
      } catch {
        this._lists = {}
      }
    }
    return this._lists
  }

  get peopleValue() { return this.lists.people || [] }
  get channelsValue() { return this.lists.channels || [] }

  typed() {
    const found = this.tokenBeforeCaret()
    if (!found) return this.close()

    const word = found.word.toLowerCase()
    const pool = found.sign === "@"
      ? this.peopleValue.map((p) => ({ insert: "@" + p.handle, label: "@" + p.handle, hint: p.name === p.handle ? "" : p.name, key: (p.handle + " " + p.name).toLowerCase() }))
      : this.channelsValue.map((c) => ({ insert: "#" + c.slug, label: "# " + c.name, hint: "", key: (c.slug + " " + c.name).toLowerCase() }))
    this.options = pool.filter((o) => o.key.includes(word)).slice(0, 6)
    this.range = found
    this.active = 0
    this.options.length ? this.draw() : this.close()
  }

  keys(event) {
    if (!this.open) return
    if (event.key === "ArrowDown" || event.key === "ArrowUp") {
      event.preventDefault()
      this.active = (this.active + (event.key === "ArrowDown" ? 1 : -1) + this.options.length) % this.options.length
      this.draw()
    } else if ((event.key === "Enter" && !event.metaKey && !event.ctrlKey) || event.key === "Tab") {
      event.preventDefault()
      this.choose(this.active)
    } else if (event.key === "Escape") {
      event.preventDefault()
      this.close()
    }
  }

  pick(event) {
    event.preventDefault()
    this.choose(Number(event.currentTarget.dataset.index))
  }

  choose(index) {
    const option = this.options[index]
    if (!option) return
    const el = this.inputTarget
    const before = el.value.slice(0, this.range.start), after = el.value.slice(this.range.end)
    el.value = before + option.insert + " " + after
    const caret = (before + option.insert + " ").length
    el.focus()
    el.setSelectionRange(caret, caret)
    this.close()
    el.dispatchEvent(new Event("input", { bubbles: true }))
  }

  // The "@word" or "#word" the caret sits at the end of, if any.
  tokenBeforeCaret() {
    const el = this.inputTarget, caret = el.selectionStart
    const match = el.value.slice(0, caret).match(/(^|\s)([@#])([\w-]{0,30})$/)
    if (!match) return null
    return { sign: match[2], word: match[3], start: caret - match[3].length - 1, end: caret }
  }

  draw() {
    this.open = true
    this.menuTarget.hidden = false
    this.menuTarget.replaceChildren(...this.options.map((option, index) => {
      const item = document.createElement("li")
      item.className = "cth-suggest-item" + (index === this.active ? " is-active" : "")
      item.setAttribute("role", "option")
      item.dataset.index = index
      item.dataset.action = "mousedown->community-mention#pick"
      const label = document.createElement("strong")
      label.textContent = option.label
      item.append(label)
      if (option.hint) {
        const hint = document.createElement("span")
        hint.textContent = option.hint
        item.append(hint)
      }
      return item
    }))
  }

  close() {
    this.open = false
    if (this.hasMenuTarget) this.menuTarget.hidden = true
  }
}
