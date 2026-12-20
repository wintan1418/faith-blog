// "Write a trailer": a short AI-written teaser for a breath, with its link and
// "Come and see.", ready to paste into a status, story or post. The member can
// edit it before copying or sharing. Two tries per breath (ShareTrailer).
const csrf = () => document.querySelector('meta[name="csrf-token"]')?.content || ""

function el(tag, attrs = {}, children = []) {
  const node = document.createElement(tag)
  for (const [key, value] of Object.entries(attrs)) {
    if (value === false || value == null) continue
    if (key === "class") node.className = value
    else if (key === "text") node.textContent = value
    else if (key.startsWith("on")) node.addEventListener(key.slice(2), value)
    else node.setAttribute(key, value === true ? "" : value)
  }
  for (const child of [].concat(children)) if (child) node.append(child)
  return node
}

export function openTrailerSheet(options) {
  const sheet = new TrailerSheet(options)
  sheet.open()
  return sheet
}

class TrailerSheet {
  constructor({ url, title, flash }) {
    this.url = url
    this.title = title
    this.flash = flash || (() => {})
    this.native = window.BrethreignNative
    this.triesLeft = null
    this.busy = false
  }

  open() {
    this.build()
    document.body.append(this.dialog)
    if (this.dialog.showModal) this.dialog.showModal()
    else this.dialog.setAttribute("open", "")
    this.load()
  }

  close() {
    this.dialog?.close?.()
    this.dialog?.remove()
  }

  build() {
    this.text = el("textarea", { class: "trailer-text", rows: "9", "aria-label": "Your trailer", "data-testid": "trailer-text", hidden: true })
    this.loading = el("div", { class: "trailer-loading" }, [
      el("span", { class: "share-sheet-spinner", "aria-hidden": "true" }),
      el("span", { text: "Reading the breath and writing your trailer…" })
    ])
    this.status = el("p", { class: "trailer-status", role: "status", "aria-live": "polite" })
    this.againButton = el("button", { type: "button", class: "share-btn", "data-testid": "trailer-again", disabled: true, onclick: () => this.generate() }, "Try again")
    this.copyButton = el("button", { type: "button", class: "share-btn", "data-testid": "trailer-copy", disabled: true, onclick: () => this.copy() }, "Copy")
    this.shareButton = el("button", { type: "button", class: "share-btn share-btn-primary", "data-testid": "trailer-share", disabled: true, onclick: () => this.share() }, "Share")

    const panel = el("div", { class: "trailer-panel" }, [
      el("header", { class: "share-sheet-head" }, [
        el("div", {}, [
          el("h2", { class: "share-sheet-title", text: "Trailer" }),
          el("p", { class: "share-sheet-sub", text: "A few lines that capture this breath, with its link. Paste it into a status, story or post. You can edit it first." })
        ]),
        el("button", { type: "button", class: "share-sheet-close", "aria-label": "Close", onclick: () => this.close() }, "×")
      ]),
      el("div", { class: "trailer-body" }, [this.loading, this.text, this.status]),
      el("footer", { class: "trailer-foot" }, [this.againButton, el("div", { class: "trailer-actions" }, [this.copyButton, this.shareButton])])
    ])

    this.dialog = el("dialog", { class: "share-sheet trailer-sheet", "aria-label": "Trailer" }, panel)
    this.dialog.addEventListener("click", (e) => { if (e.target === this.dialog) this.close() })
    this.dialog.addEventListener("close", () => this.dialog.remove())
  }

  // The last trailer, if there is one (free); otherwise write the first.
  async load() {
    const data = await this.request("GET")
    if (data?.text) this.show(data)
    else if (data) this.generate()
  }

  async generate() {
    if (this.busy) return
    this.busy = true
    this.setLoading(true)
    const data = await this.request("POST")
    this.busy = false
    if (data) this.show(data)
  }

  async request(method) {
    try {
      const response = await fetch(this.url, { method, headers: { Accept: "application/json", "X-CSRF-Token": csrf() }, credentials: "same-origin" })
      const data = await response.json().catch(() => ({}))
      if (!response.ok) {
        this.show(data, data.error || "Couldn't write a trailer just now. Please try again.")
        return null
      }
      return data
    } catch {
      this.show({}, "Couldn't reach Brethreign. Check your connection.")
      return null
    }
  }

  setLoading(on) {
    this.loading.hidden = !on
    this.text.hidden = on || !this.text.value
    ;[this.againButton, this.copyButton, this.shareButton].forEach(b => { b.disabled = on || b.disabled })
    if (on) this.status.textContent = ""
  }

  show(data, error = null) {
    this.loading.hidden = true
    if (data.text) this.text.value = data.text
    this.text.hidden = !this.text.value
    if ("tries_left" in data) this.triesLeft = data.tries_left
    const hasText = !!this.text.value
    this.copyButton.disabled = !hasText
    this.shareButton.disabled = !hasText
    const unlimited = this.triesLeft === null || this.triesLeft === undefined
    this.againButton.disabled = !unlimited && this.triesLeft <= 0
    this.againButton.textContent = unlimited ? "Try again" : (this.triesLeft > 0 ? `Try again (${this.triesLeft} left)` : "No tries left")
    this.status.textContent = error || ""
    this.status.classList.toggle("is-error", !!error)
  }

  async copy() {
    const value = this.text.value
    if (this.native?.copy) { this.native.copy(value); this.flash("Trailer copied"); return }
    try {
      await navigator.clipboard.writeText(value)
      this.status.textContent = "Copied. Paste it into your status with the flyer or a snapshot."
    } catch {
      this.text.focus()
      this.text.select()
      this.status.textContent = "Selected. Copy it from here."
    }
  }

  async share() {
    const value = this.text.value
    if (this.native?.share) { this.native.share(value, this.title); return }
    if (navigator.share) {
      try { await navigator.share({ text: value }); return } catch (error) { if (error?.name === "AbortError") return }
    }
    this.copy()
  }
}
