import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// The server tells every open community page "post 12 changed" with a tiny
// stream action; it carries no content, so nobody is sent a post they may
// not see. This turns it into a page event the controller below listens for.
Turbo.StreamActions.community_live = function () {
  document.dispatchEvent(new CustomEvent("community:live", {
    detail: { id: this.getAttribute("target").replace("cw-post-", ""), kind: this.dataset.kind }
  }))
}

// Keeps a community stream current without reloading. When a post is
// written, replied to, reacted to, edited or removed, the page fetches that
// one post (drawn for this person) and puts it in place:
//   - a new post goes to the top, under any pinned ones
//   - a changed post is swapped in, keeping an open thread open
//   - while you are typing inside a post, only its replies, reactions and
//     poll are refreshed, so the keyboard and your words are left alone
//   - a removed post disappears
export default class extends Controller {
  static targets = ["pill", "empty", "list"]
  static values = { url: String, channel: String, insert: Boolean }

  connect() {
    this.timers = new Map()
    this.heard = (event) => this.changed(event.detail)
    document.addEventListener("community:live", this.heard)
  }

  disconnect() {
    document.removeEventListener("community:live", this.heard)
    this.timers.forEach((timer) => clearTimeout(timer))
  }

  // Several signals for one post in quick succession become one fetch.
  changed({ id, kind }) {
    clearTimeout(this.timers.get(id))
    this.timers.set(id, setTimeout(() => this.refresh(id, kind), 250))
  }

  async refresh(id, kind) {
    const current = document.getElementById("cw-post-" + id)
    if (kind === "remove") return this.remove(current)
    if (!current && (!this.insertValue || kind !== "post")) return

    const query = new URLSearchParams({ seen: 1 })
    if (this.channelValue) query.set("channel", this.channelValue)
    let response
    try {
      response = await fetch(`${this.urlValue}/${id}?${query}`, { headers: { Accept: "text/html", "X-Requested-With": "XMLHttpRequest" }, credentials: "same-origin" })
    } catch (error) {
      return // offline: the next visit shows it
    }
    if (response.status === 404) return this.remove(current)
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
  }

  // Refreshes the parts of a post that others change, leaving the rest.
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
    const pinned = this.listTarget.querySelectorAll(":scope > .cm-post.is-pinned")
    pinned.length ? pinned[pinned.length - 1].after(fresh) : this.listTarget.prepend(fresh)
    if (this.hasEmptyTarget) this.emptyTarget.hidden = true
    // Reading further down? Say there is something new instead of jumping.
    if (this.hasPillTarget && this.listTarget.getBoundingClientRect().top < -200) {
      this.newest = fresh
      this.pillTarget.hidden = false
    }
  }

  showNew() {
    this.pillTarget.hidden = true
    this.newest?.scrollIntoView({ behavior: "smooth", block: "center" })
  }

  remove(post) {
    post?.remove()
    if (this.hasEmptyTarget && !this.listTarget.querySelector(".cm-post")) this.emptyTarget.hidden = false
  }
}
