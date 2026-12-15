import { Controller } from "@hotwired/stimulus"
import { restoreTypingScroll } from "../caret_in_view"

// The community post editor: formatting buttons that wrap the selection, a box
// that grows with the text, a live character count, Ctrl/Cmd + Enter to post,
// pictures (up to four) and files (up to three), named under the box once
// chosen, and a draft kept on this device until the post is sent.
export default class extends Controller {
  static targets = ["input", "count", "submit", "files", "docs", "picked"]
  static values = { key: String }

  connect() {
    const saved = this.read()
    if (saved && !this.inputTarget.value) this.inputTarget.value = saved
    this.changed()
  }

  changed() {
    const el = this.inputTarget
    const scrolled = el.scrollTop
    el.style.height = "auto"
    const needed = el.scrollHeight + 2
    el.style.height = Math.min(needed, 420) + "px"
    if (needed > 420) restoreTypingScroll(el, scrolled)
    const left = el.maxLength - el.value.length
    if (this.hasCountTarget) {
      this.countTarget.textContent = el.value.length > el.maxLength * 0.8 ? left + " left" : ""
      this.countTarget.classList.toggle("is-low", left < 100)
    }
    if (this.hasSubmitTarget) this.submitTarget.disabled = el.value.trim().length === 0 && !this.hasPictures
    this.write(el.value)
  }

  get hasPictures() {
    return (this.hasFilesTarget && this.filesTarget.files.length > 0) || (this.hasDocsTarget && this.docsTarget.files.length > 0)
  }

  // Pictures or files were chosen: keep the first four pictures and the
  // first three files, and say what will be posted.
  picked() {
    const notes = []
    const lines = [
      this.hasFilesTarget ? this.keep(this.filesTarget, 4, "picture", notes) : "",
      this.hasDocsTarget ? this.keep(this.docsTarget, 3, "file", notes) : ""
    ].filter(Boolean)
    if (this.hasPickedTarget) {
      this.pickedTarget.hidden = lines.length === 0
      this.pickedTarget.textContent = lines.concat(notes).join(" ")
    }
    this.changed()
  }

  // Trims the input to `limit` files and returns "2 pictures: a.jpg, b.jpg."
  keep(input, limit, word, notes) {
    if (input.files.length > limit) {
      const kept = new DataTransfer()
      Array.from(input.files).slice(0, limit).forEach((file) => kept.items.add(file))
      input.files = kept.files
      notes.push(`Only the first ${limit} ${word}s were kept.`)
    }
    const names = Array.from(input.files).map((file) => file.name)
    return names.length ? `${names.length} ${word}${names.length === 1 ? "" : "s"}: ${names.join(", ")}.` : ""
  }

  keys(event) {
    if (event.defaultPrevented) return // the @ and # picker took this key
    if (event.key === "Enter" && (event.metaKey || event.ctrlKey)) {
      event.preventDefault()
      if (this.inputTarget.value.trim() || this.hasPictures) this.element.requestSubmit()
    }
  }

  bold() { this.wrap("**", "**", "bold text") }
  italic() { this.wrap("*", "*", "italic text") }
  link() { this.wrap("", "", "https://") }

  list() {
    const el = this.inputTarget, start = el.selectionStart, end = el.selectionEnd
    const before = el.value.slice(0, start), chosen = el.value.slice(start, end) || "First point"
    const lines = chosen.split("\n").map((line) => "- " + line.replace(/^\s*[-•]\s+/, "")).join("\n")
    const lead = before && !before.endsWith("\n") ? "\n" : ""
    this.replace(start, end, lead + lines)
  }

  wrap(open, close, placeholder) {
    const el = this.inputTarget, start = el.selectionStart, end = el.selectionEnd
    const chosen = el.value.slice(start, end) || placeholder
    this.replace(start, end, open + chosen + close, start + open.length, start + open.length + chosen.length)
  }

  replace(start, end, text, selectFrom, selectTo) {
    const el = this.inputTarget
    el.focus()
    el.setRangeText(text, start, end, "end")
    if (selectFrom !== undefined) el.setSelectionRange(selectFrom, selectTo)
    this.changed()
  }

  sent() { this.write("") }

  read() { try { return localStorage.getItem("brethreign:" + this.keyValue) } catch (e) { return null } }
  write(value) {
    try { value ? localStorage.setItem("brethreign:" + this.keyValue, value) : localStorage.removeItem("brethreign:" + this.keyValue) } catch (e) { /* private mode */ }
  }
}
