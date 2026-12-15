import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// The server tells every open community page "message 12 changed" with a
// tiny stream action; it carries no content, so nobody is sent a message
// they may not see. This turns it into a page event the controller below
// listens for.
Turbo.StreamActions.community_live = function () {
  document.dispatchEvent(new CustomEvent("community:live", {
    detail: { id: this.getAttribute("target").replace("cw-post-", ""), kind: this.dataset.kind }
  }))
}

// A channel's message list. It opens at the newest message (or the first
// unread one), stays at the bottom as messages arrive while you are there,
// and shows "New messages" when one arrives while you are reading further
// up. When a message is written, replied to, reacted to, edited or removed,
// the page fetches that one message (drawn for this person) and puts it in
// place:
//   - a new message goes to the bottom
//   - a changed message is swapped in, keeping an open thread open
//   - while you are typing inside a message, only its replies, reactions
//     and poll are refreshed, so the keyboard and your words are left alone
//   - a removed message disappears
export default class extends Controller {
  static targets = ["pill", "empty", "list", "scroll"]
  static values = { url: String, channel: String, general: Boolean, insert: Boolean }

  connect() {
    this.timers = new Map()
    this.atBottom = true
    this.heard = (event) => this.changed(event.detail)
    this.sent = () => { this.atBottom = true; this.toBottom() }
    document.addEventListener("community:live", this.heard)
    window.addEventListener("community:sent", this.sent)
    // Anything added to the list while you are at the bottom keeps you there.
    this.watcher = new MutationObserver(() => {
      if (this.hasEmptyTarget) this.emptyTarget.hidden = !!this.listTarget.querySelector(".cm-post")
      if (this.atBottom) this.toBottom()
    })
    this.watcher.observe(this.listTarget, { childList: true })
    requestAnimationFrame(() => this.start())
  }

  disconnect() {
    document.removeEventListener("community:live", this.heard)
    window.removeEventListener("community:sent", this.sent)
    this.watcher?.disconnect()
    this.timers.forEach((timer) => clearTimeout(timer))
  }

  // Where to open: the message an alert pointed at, else the first unread
  // one, else the newest.
  start() {
    const linked = window.location.hash.startsWith("#cw-post-") && document.getElementById(window.location.hash.slice(1))
    const firstNew = this.listTarget.querySelector(".cm-post.is-new")
    if (linked) linked.scrollIntoView({ block: "center" })
    else if (firstNew && this.insertValue) firstNew.scrollIntoView({ block: "center" })
    else if (this.insertValue) this.toBottom()
    this.scrolled()
    // Pictures finishing loading must not leave you short of the bottom.
    this.listTarget.querySelectorAll("img").forEach((img) => {
      if (!img.complete) img.addEventListener("load", () => { if (this.atBottom) this.toBottom() }, { once: true })
    })
  }

  scrolled() {
    const box = this.scrollTarget
    this.atBottom = box.scrollHeight - box.scrollTop - box.clientHeight < 140
    if (this.atBottom && this.hasPillTarget) this.pillTarget.hidden = true
  }

  toBottom() { this.scrollTarget.scrollTop = this.scrollTarget.scrollHeight }

  showNew() {
    this.pillTarget.hidden = true
    this.scrollTarget.scrollTo({ top: this.scrollTarget.scrollHeight, behavior: "smooth" })
  }

  // Several signals for one message in quick succession become one fetch.
  changed({ id, kind }) {
    clearTimeout(this.timers.get(id))
    this.timers.set(id, setTimeout(() => this.refresh(id, kind), 250))
  }

  async refresh(id, kind) {
    const current = document.getElementById("cw-post-" + id)
    if (kind === "remove") return current?.remove()
    if (!current && (!this.insertValue || kind !== "post")) return

    const query = new URLSearchParams({ seen: 1 })
    if (this.channelValue) query.set("channel", this.channelValue)
    if (this.generalValue) query.set("general", 1)
    let response
    try {
      response = await fetch(`${this.urlValue}/${id}?${query}`, { headers: { Accept: "text/html", "X-Requested-With": "XMLHttpRequest" }, credentials: "same-origin" })
    } catch (error) {
      return // offline: the next visit shows it
    }
    if (response.status === 404) return current?.remove()
    if (response.status !== 200) return

    const holder = document.createElement("template")
    holder.innerHTML = (await response.text()).trim()
    const fresh = holder.content.firstElementChild
    if (!fresh) return
    const now = document.getElementById("cw-post-" + id)
    now ? this.update(now, fresh) : this.add(fresh)
  }

  update(old, fresh) {
    const typing = old.contains(document.activeElement) && /^(TEXTAREA|INPUT)$/.test(document.activeElement.tagName)
    if (typing || old.querySelector(".cch-edit[open]")) return this.patch(old, fresh)

    const openThread = old.querySelector(".cth-thread")?.open
    const draft = old.querySelector(".cth-reply-input")?.value
    old.replaceWith(fresh)
    const thread = fresh.querySelector(".cth-thread")
    if (thread && openThread) thread.open = true
    const input = fresh.querySelector(".cth-reply-input")
    if (input && draft) input.value = draft
    if (this.atBottom) this.toBottom()
  }

  // Refreshes the parts of a message that others change, leaving the rest.
  patch(old, fresh) {
    fresh.querySelectorAll("[id^='reactions_'], .cpl").forEach((part) => {
      const mine = part.id && old.querySelector("#" + CSS.escape(part.id))
      if (mine && !mine.contains(document.activeElement)) mine.replaceWith(part)
    })
    const body = old.querySelector(".cth-thread-body")
    const form = body?.querySelector(".cth-reply-form")
    if (!body || !form) return
    const wanted = new Set()
    fresh.querySelectorAll(".cth-reply").forEach((reply) => {
      wanted.add(reply.id)
      const existing = body.querySelector("#" + CSS.escape(reply.id))
      if (!existing) body.insertBefore(reply, form)
      else if (!existing.contains(document.activeElement) && !existing.querySelector(".cch-edit[open]")) existing.replaceWith(reply)
    })
    body.querySelectorAll(".cth-reply").forEach((reply) => { if (!wanted.has(reply.id)) reply.remove() })
    const summary = fresh.querySelector(".cth-thread-toggle"), mineSummary = old.querySelector(".cth-thread-toggle")
    if (summary && mineSummary) mineSummary.replaceWith(summary)
  }

  add(fresh) {
    fresh.classList.add("is-new")
    const wasAtBottom = this.atBottom
    this.listTarget.append(fresh)
    // Reading further up? Say there is something new instead of jumping.
    if (!wasAtBottom && this.hasPillTarget) this.pillTarget.hidden = false
  }
}
