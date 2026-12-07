import { Controller } from "@hotwired/stimulus"

// Keeps what you're writing on this device as you type, and puts it back if
// the editor ever comes back empty: the app reloading the screen, the page
// being rebuilt, the phone dropping the page in the background. Members kept
// finding the composer blank mid-breath ("I typed and it was empty").
//
// Saved per form (data-draft-keeper-key-value) in localStorage for 2 days.
// Cleared when the breath is sent, or when the writer deletes it all.
const PREFIX = "brethreign:draft:"
const MAX_AGE = 2 * 24 * 60 * 60 * 1000

export default class extends Controller {
  static values = { key: String }

  connect() {
    this.storeKey = PREFIX + (this.keyValue || "default")
    this.onChange = () => this.save()
    this.onInit = () => this.restore()
    this.onBeforeInput = (event) => { this.lastInputType = event.inputType; this.lastInputAt = Date.now() }
    this.onSubmitEnd = (event) => { if (event.detail?.success) this.clear() }
    this.element.addEventListener("trix-change", this.onChange)
    this.element.addEventListener("trix-initialize", this.onInit)
    this.element.addEventListener("beforeinput", this.onBeforeInput, true)
    this.element.addEventListener("turbo:submit-end", this.onSubmitEnd)
    this.onVisible = () => { if (document.visibilityState === "visible") this.restore() }
    document.addEventListener("visibilitychange", this.onVisible)
    // Already initialised (editor loaded before this controller connected).
    if (this.editor()) this.restore()
  }

  disconnect() {
    this.element.removeEventListener("trix-change", this.onChange)
    this.element.removeEventListener("trix-initialize", this.onInit)
    this.element.removeEventListener("beforeinput", this.onBeforeInput, true)
    this.element.removeEventListener("turbo:submit-end", this.onSubmitEnd)
    document.removeEventListener("visibilitychange", this.onVisible)
  }

  editor() { return this.element.querySelector("trix-editor")?.editor }
  titleField() { return this.element.querySelector("input[name$='[title]']") }

  save() {
    const editor = this.editor()
    if (!editor) return
    const text = editor.getDocument().toString().trim()
    if (text === "") {
      // Only the writer emptying it counts; a blank editor from a reload doesn't.
      const deleting = this.lastInputType?.startsWith("delete") && Date.now() - (this.lastInputAt || 0) < 3000
      if (deleting) this.clear()
      return
    }
    try {
      localStorage.setItem(this.storeKey, JSON.stringify({
        html: this.element.querySelector("input[type=hidden][name$='[content]']")?.value || "",
        title: this.titleField()?.value || "",
        at: Date.now()
      }))
    } catch (_) { /* storage full or blocked: nothing to keep */ }
  }

  restore() {
    const editor = this.editor()
    if (!editor || editor.getDocument().toString().trim() !== "") return
    let saved
    try { saved = JSON.parse(localStorage.getItem(this.storeKey) || "null") } catch (_) { saved = null }
    if (!saved || !saved.html || Date.now() - saved.at > MAX_AGE) return
    editor.loadHTML(saved.html)
    editor.setSelectedRange(editor.getDocument().getLength() - 1)
    const title = this.titleField()
    if (title && !title.value && saved.title) title.value = saved.title
    this.element.querySelector("trix-editor")?.setAttribute("data-pristine-touched", "1")
  }

  clear() {
    try { localStorage.removeItem(this.storeKey) } catch (_) {}
  }
}
