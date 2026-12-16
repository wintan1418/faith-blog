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
// Only the latest page of messages comes with the page. Scrolling near the
// top fetches the page before it and slips it in above without moving what
// you are reading; a link to an older message fetches pages until it is there.
export default class extends Controller {
  static targets = ["pill", "empty", "list", "scroll", "older"]
  static values = { url: String, older: String, channel: String, general: Boolean, insert: Boolean }

  connect() {
    this.timers = new Map()
    this.atBottom = true
    this.heard = (event) => this.changed(event.detail)
    this.sent = () => { this.atBottom = true; this.toBottom() }
    this.jump = (event) => this.followLink(event)
    document.addEventListener("click", this.jump)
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
    document.removeEventListener("click", this.jump)
    this.topWatcher?.disconnect()
    document.removeEventListener("community:live", this.heard)
    window.removeEventListener("community:sent", this.sent)
    this.watcher?.disconnect()
    this.timers.forEach((timer) => clearTimeout(timer))
    clearTimeout(this.restTimer)
  }

  // ── Older messages ────────────────────────────────────────────────────

  // Each loader that appears is watched; when it comes near the top of the
  // list, the page before is fetched.
  olderTargetConnected(loader) {
    this.topWatcher ||= new IntersectionObserver((entries) => {
      if (entries.some((entry) => entry.isIntersecting)) this.loadOlder()
    }, { root: this.scrollTarget, rootMargin: "800px 0px 0px 0px" })
    this.topWatcher.observe(loader)
  }

  olderTargetDisconnected(loader) { this.topWatcher?.unobserve(loader) }

  async loadOlder(until = null) {
    if (this.loading || !this.hasOlderTarget) return false
    const loader = this.olderTarget
    this.loading = true
    const query = new URLSearchParams({ before: loader.dataset.before })
    if (until) query.set("until", until)
    if (this.channelValue) query.set("channel", this.channelValue)
    try {
      const response = await fetch(`${this.olderValue}?${query}`, { headers: { Accept: "text/html", "X-Requested-With": "XMLHttpRequest" }, credentials: "same-origin" })
      if (!response.ok) throw new Error(response.status)
      const holder = document.createElement("template")
      holder.innerHTML = await response.text()
      this.prepend(loader, holder.content)
      return true
    } catch {
      loader.classList.add("is-failed")
      loader.querySelector("span:last-child").textContent = "Couldn't load earlier messages. Scroll to try again."
      return false
    } finally {
      this.loading = false
    }
  }

  // Puts an older page above the list, keeping your place: the list grows
  // upwards and the scroll position moves by exactly what was added.
  prepend(loader, page) {
    const box = this.scrollTarget
    const fromBottom = box.scrollHeight - box.scrollTop
    const firstDay = this.listTarget.querySelector(".csl-day")
    const days = page.querySelectorAll(".csl-day")
    const lastNewDay = days[days.length - 1]
    // The day line at the join would show twice: keep the earlier one.
    if (firstDay && lastNewDay && firstDay.dataset.day === lastNewDay.dataset.day) firstDay.remove()
    loader.replaceWith(page)
    box.scrollTop = box.scrollHeight - fromBottom
  }

  // A link to a message further back than the page loaded: fetch everything
  // down to it in one request, then show it.
  async reveal(id) {
    while (this.loading) await new Promise((resolve) => setTimeout(resolve, 50))
    if (!document.getElementById(id)) await this.loadOlder(id.replace("cw-post-", ""))
    const target = document.getElementById(id)
    if (!target) return false
    target.scrollIntoView({ block: "center" })
    target.classList.add("is-found")
    setTimeout(() => target.classList.remove("is-found"), 2200)
    return true
  }

  followLink(event) {
    const link = event.target.closest("a[href]")
    if (!link) return
    const url = new URL(link.href, window.location.href)
    if (url.pathname !== window.location.pathname || !url.hash.startsWith("#cw-post-")) return
    if (url.search && url.search !== window.location.search) return
    const id = url.hash.slice(1)
    if (document.getElementById(id)) return // already here: the browser scrolls to it
    event.preventDefault()
    this.reveal(id)
  }

  // Where to open: the message an alert pointed at, else the first unread
  // one, else the newest.
  start() {
    const wanted = window.location.hash.startsWith("#cw-post-") && window.location.hash.slice(1)
    if (wanted && !document.getElementById(wanted) && this.hasOlderTarget) {
      this.toBottom()
      this.reveal(wanted)
      return this.scrolled()
    }
    const linked = wanted && document.getElementById(wanted)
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
    this.settleDays()
    const box = this.scrollTarget
    this.atBottom = box.scrollHeight - box.scrollTop - box.clientHeight < 140
    if (this.atBottom && this.hasPillTarget) this.pillTarget.hidden = true
  }

  // The day pill floats at the top while you scroll, then fades once you
  // stop, so it never sits over someone's words.
  settleDays() {
    this.scrollTarget.querySelectorAll(".csl-day.is-resting").forEach((day) => day.classList.remove("is-resting"))
    clearTimeout(this.restTimer)
    this.restTimer = setTimeout(() => {
      const top = this.scrollTarget.getBoundingClientRect().top
      this.scrollTarget.querySelectorAll(".csl-day").forEach((day) => {
        if (Math.abs(day.getBoundingClientRect().top - top - 8) < 2) day.classList.add("is-resting")
      })
    }, 1200)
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
    fresh.classList.add("is-new", "is-arriving")
    fresh.addEventListener("animationend", () => fresh.classList.remove("is-arriving"), { once: true })
    const wasAtBottom = this.atBottom
    this.listTarget.append(fresh)
    // Reading further up? Say there is something new instead of jumping.
    if (!wasAtBottom && this.hasPillTarget) this.pillTarget.hidden = false
  }
}
