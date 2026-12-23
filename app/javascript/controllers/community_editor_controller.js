import { Controller } from "@hotwired/stimulus"
import { restoreTypingScroll } from "../caret_in_view"

// The community post editor: formatting buttons that wrap the selection, a box
// that grows with the text, a live character count, Ctrl/Cmd + Enter to post,
// pictures (up to four) and files (up to three), named under the box once
// chosen, a voice note recorded on the spot, a poll, and a draft kept on this
// device until the message is sent. Sending does not reload the page: the
// box is cleared and the list is told to show the newest message.
export default class extends Controller {
  static targets = ["input", "count", "submit", "files", "docs", "picked", "poll", "pollBtn", "mic"]
  static values = { key: String }

  connect() {
    const saved = this.read()
    if (saved && !this.inputTarget.value) this.inputTarget.value = saved
    // Recording needs a microphone the page is allowed to ask for.
    if (this.hasMicTarget) this.micTarget.hidden = !(navigator.mediaDevices?.getUserMedia && window.MediaRecorder && window.DataTransfer)
    this.changed()
  }

  disconnect() { this.stopRecording(true) }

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

  bold() { this.toggleStars(2, "bold text") }
  italic() { this.toggleStars(1, "italic text") }

  // A tool was pressed while typing: keep the focus (and the keyboard) on the
  // words. Without this the empty box folds to one line on Android before the
  // tap lands, so the tool never runs. Clicks still go through.
  holdFocus(event) {
    if (document.activeElement === this.inputTarget) event.preventDefault()
  }

  // Bold (**) and italic (*) switch off when pressed again on text that already
  // has them, instead of piling up stars. ***both*** counts as either.
  toggleStars(size, placeholder) {
    const el = this.inputTarget, value = el.value, start = el.selectionStart, end = el.selectionEnd
    const run = (from, step) => { let n = 0; while (value[from + n * step] === "*") n++; return n }
    const around = Math.min(run(start - 1, -1), run(end, 1))
    const on = start !== end && (around === size || around === 3)
    if (!on) return this.wrap("*".repeat(size), "*".repeat(size), placeholder)

    const chosen = value.slice(start, end)
    this.replace(start - size, end + size, chosen, start - size, end - size)
  }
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

  // The message went (the server answered without sending us elsewhere):
  // clear the box for the next one.
  sent(event) {
    if (event.target !== this.element) return
    const response = event.detail?.fetchResponse
    if (!event.detail?.success || response?.redirected) return
    this.write("")
    this.element.reset()
    if (this.hasPollTarget) this.pollTarget.hidden = true
    if (this.hasPollBtnTarget) this.pollBtnTarget.setAttribute("aria-expanded", "false")
    if (this.hasPickedTarget) { this.pickedTarget.hidden = true; this.pickedTarget.textContent = "" }
    this.changed()
    window.dispatchEvent(new CustomEvent("community:sent"))
    this.inputTarget.focus()
  }

  // Show or put away the poll options. Put away, they are emptied, so a
  // poll is only sent when it is showing.
  poll() {
    const show = this.pollTarget.hidden
    this.pollTarget.hidden = !show
    this.pollBtnTarget.setAttribute("aria-expanded", String(show))
    if (show) this.pollTarget.querySelector("input")?.focus()
    else this.pollTarget.querySelectorAll("input").forEach((input) => { input.value = "" })
  }

  // Tap the microphone to start a voice note, tap again to stop. The
  // recording joins the files to be sent (up to three minutes).
  async record() {
    if (this.recorder) return this.stopRecording()
    let stream
    try {
      stream = await navigator.mediaDevices.getUserMedia({ audio: true })
    } catch (error) {
      return this.say("The microphone is not allowed here. You can attach an audio file instead.")
    }
    const chunks = []
    const recorder = new MediaRecorder(stream)
    const started = Date.now()
    this.recorder = recorder
    recorder.ondataavailable = (event) => { if (event.data.size) chunks.push(event.data) }
    recorder.onstop = () => {
      stream.getTracks().forEach((track) => track.stop())
      clearInterval(this.clock)
      this.recorder = null
      this.micTarget.classList.remove("is-recording")
      if (this.discard || chunks.length === 0) return
      const type = (recorder.mimeType || "audio/webm").split(";")[0]
      const ending = type.includes("mp4") ? "m4a" : type.includes("ogg") ? "ogg" : "webm"
      const stamp = new Date().toISOString().slice(0, 16).replace(/[:T]/g, "-")
      const kept = new DataTransfer()
      Array.from(this.docsTarget.files).forEach((file) => kept.items.add(file))
      kept.items.add(new File(chunks, `voice-note-${stamp}.${ending}`, { type }))
      this.docsTarget.files = kept.files
      this.picked()
    }
    recorder.start()
    this.micTarget.classList.add("is-recording")
    const tick = () => {
      const seconds = Math.floor((Date.now() - started) / 1000)
      this.say(`Recording ${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, "0")}. Tap the microphone again to stop.`)
      if (seconds >= 180) this.stopRecording()
    }
    tick()
    this.clock = setInterval(tick, 1000)
  }

  stopRecording(discard = false) {
    this.discard = discard
    if (this.recorder && this.recorder.state !== "inactive") this.recorder.stop()
  }

  say(message) {
    if (!this.hasPickedTarget) return
    this.pickedTarget.hidden = false
    this.pickedTarget.textContent = message
  }

  read() { try { return localStorage.getItem("brethreign:" + this.keyValue) } catch (e) { return null } }
  write(value) {
    try { value ? localStorage.setItem("brethreign:" + this.keyValue, value) : localStorage.removeItem("brethreign:" + this.keyValue) } catch (e) { /* private mode */ }
  }
}
