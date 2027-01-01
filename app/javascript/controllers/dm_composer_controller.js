import { Controller } from "@hotwired/stimulus"
import { restoreTypingScroll } from "../caret_in_view"

// Two responsibilities for the DM composer:
//   1. Show inline previews for any images the user attached.
//   2. Record a voice note via MediaRecorder, attach the resulting blob
//      to the form via a DataTransfer-backed FileList so submitting the
//      form ships it like any other file upload.
export default class extends Controller {
  static targets = ["previews", "imageInput", "recordBtn", "sendBtn", "voicePreview", "voiceLength", "voiceField", "bodyInput", "scriptureField", "scripturePreview", "scriptureLabel", "versePanel", "verseInput", "nudge", "nudgeText", "nudgeSuggestion", "recordingBar", "recordingTime", "voiceAudio", "replyBar", "replyName", "replySnippet", "replyField", "documentInput", "documentPreviews"]
  static values  = { gentlenessUrl: String }

  connect() {
    // "Reply" on any message in the chat quotes it in this composer.
    this.onReplyClick = (event) => {
      const button = event.target.closest?.(".msg-action--reply")
      if (button) { event.preventDefault(); event.stopPropagation(); this.startReply(button.dataset) }
    }
    document.addEventListener("click", this.onReplyClick, true)
    // Hide mic if browser can't record; force send-button visibility.
    if (this.hasRecordBtnTarget && !(navigator.mediaDevices && window.MediaRecorder)) {
      this.recordBtnTarget.classList.add("hidden")
      if (this.hasSendBtnTarget) this.sendBtnTarget.classList.remove("hidden")
    }
    this.syncTrailingAction()
    this.autosize()
    // A greeting typed in for them (?draft=) is measured before layout and
    // fonts settle, which cut its last line off: measure again once they have.
    requestAnimationFrame(() => this.autosize())
    document.fonts?.ready?.then(() => this.autosize())
  }

  disconnect() {
    document.removeEventListener("click", this.onReplyClick, true)
    clearTimeout(this.toneTimer)
  }

  startReply({ replyId, replyName, replySnippet }) {
    if (!this.hasReplyBarTarget || !replyId) return
    this.replyFieldTarget.value = replyId
    this.replyNameTarget.textContent = replyName || ""
    this.replySnippetTarget.textContent = replySnippet || ""
    this.replyBarTarget.classList.remove("hidden")
    if (this.hasBodyInputTarget) this.bodyInputTarget.focus()
  }

  cancelReply(event) {
    if (event) event.preventDefault()
    if (!this.hasReplyBarTarget) return
    this.replyFieldTarget.value = ""
    this.replyBarTarget.classList.add("hidden")
  }

  onInput() {
    this.syncTrailingAction()
    this.autosize()
    this.scheduleToneCheck()
  }

  // Grow the textarea with its content, up to the CSS max-height, then let
  // it scroll. The pill keeps its single-row height until a second line is
  // actually needed, so a short message still reads as a chat pill.
  autosize() {
    if (!this.hasBodyInputTarget) return
    const el = this.bodyInputTarget
    const max = parseFloat(getComputedStyle(el).maxHeight) || 180

    const scrolled = el.scrollTop
    el.style.height = "auto"
    const needed = el.scrollHeight
    const next = Math.min(needed, max)
    el.style.height = `${next}px`
    el.style.overflowY = needed > max ? "auto" : "hidden"
    // Measuring resets the box to its top; past its tallest size that hid
    // every new word. Put it back on the line being typed.
    if (needed > max) restoreTypingScroll(el, scrolled)

    const grown = next > (parseFloat(getComputedStyle(el).minHeight) || 0) + 24
    el.closest(".inbox-composer-pill")?.classList.toggle("is-tall", grown)

    // A taller composer eats into the thread; keep the newest message in
    // view if the reader was already looking at it.
    const thread = document.getElementById("messages")
    if (thread && thread.scrollHeight - thread.scrollTop - thread.clientHeight < 160) {
      thread.scrollTop = thread.scrollHeight
    }
  }

  onKeydown(event) {
    if (event.key !== "Enter" || event.isComposing) return
    // On a computer Enter sends and Shift+Enter starts a new line. On a phone
    // the keyboard's Enter is a new line (the Send button sends). Cmd/Ctrl +
    // Enter sends everywhere.
    const send = event.metaKey || event.ctrlKey || (!event.shiftKey && !event.altKey && !this.touchScreen())
    if (!send) return

    event.preventDefault()
    if (this.hasSendBtnTarget && this.sendBtnTarget.classList.contains("hidden")) return // nothing to send yet
    this.element.requestSubmit()
  }

  touchScreen() {
    return window.matchMedia("(pointer: coarse)").matches
  }

  syncTrailingAction() {
    if (!this.hasRecordBtnTarget || !this.hasSendBtnTarget) return
    const hasText  = this.hasBodyInputTarget && this.bodyInputTarget.value.trim().length > 0
    const hasFiles = this.hasImageInputTarget && this.imageInputTarget.files && this.imageInputTarget.files.length > 0
    const hasDocs  = this.hasDocumentInputTarget && this.documentInputTarget.files && this.documentInputTarget.files.length > 0
    const hasVoice = this.hasVoicePreviewTarget && !this.voicePreviewTarget.classList.contains("hidden")
    const hasVerse = this.hasScriptureFieldTarget && this.scriptureFieldTarget.value.trim().length > 0
    const showSend = hasText || hasFiles || hasDocs || hasVoice || hasVerse

    this.recordBtnTarget.classList.toggle("hidden", showSend)
    this.sendBtnTarget.classList.toggle("hidden", !showSend)
  }

  // ---- Kindness nudge -----------------------------------------------------
  // The tone of a longer message is read in the background while it's being
  // typed. Send never waits for it: tapping Send sends at once, unless the
  // reading for exactly this text already came back confidently "harsh",
  // which pauses to offer a gentler rephrase. (It used to be checked only
  // when Send was tapped, holding the message for the AI's 1-4 seconds.)

  scheduleToneCheck() {
    clearTimeout(this.toneTimer)
    this.toneApproved = false
    if (!this.hasGentlenessUrlValue || !this.gentlenessUrlValue || !this.hasBodyInputTarget) return
    const text = this.bodyInputTarget.value.trim()
    if (text.length < 25) return                        // too short to read tone
    this.toneTimer = setTimeout(() => this.readTone(text), 1200)
  }

  async readTone(text) {
    if (this.toneText === text) return                  // already read (or reading) this text
    this.toneText = text
    this.toneResult = null
    let data = null
    try { data = await this.postJson(this.gentlenessUrlValue, { content: text }) } catch (_e) { data = null }
    if (this.toneText === text) this.toneResult = data
  }

  onSubmit(event) {
    clearTimeout(this.toneTimer)
    if (this.toneApproved || !this.hasBodyInputTarget) return
    const text = this.bodyInputTarget.value.trim()
    const data = this.toneText === text ? this.toneResult : null
    const harsh = data && data.ok && data.tone === "harsh" && Number(data.confidence || 0) >= 0.5
    if (!harsh) return                                  // send now

    event.preventDefault()
    this.showNudge(data)
  }

  approveAndSend() {
    this.toneApproved = true
    this.hideNudge()
    this.element.requestSubmit()
  }

  showNudge({ nudge, suggestion }) {
    if (!this.hasNudgeTarget) { this.approveAndSend(); return }

    if (this.hasNudgeTextTarget) {
      this.nudgeTextTarget.textContent = nudge || "Consider whether this could wound before you send it."
    }
    if (this.hasNudgeSuggestionTarget) {
      const soft = (suggestion || "").trim()
      this._suggestion = soft || null
      this.nudgeSuggestionTarget.textContent = soft
      this.nudgeSuggestionTarget.classList.toggle("hidden", !soft)
    }
    this.nudgeTarget.classList.remove("hidden")
  }

  hideNudge() {
    if (this.hasNudgeTarget) this.nudgeTarget.classList.add("hidden")
  }

  useSuggestion(event) {
    if (event) event.preventDefault()
    if (this._suggestion && this.hasBodyInputTarget) {
      this.bodyInputTarget.value = this._suggestion
      this.bodyInputTarget.dispatchEvent(new Event("input", { bubbles: true }))
      this.bodyInputTarget.focus()
    }
    this.hideNudge()
    this.toneApproved = false        // the softened text gets its own reading
  }

  sendAnyway(event) {
    if (event) event.preventDefault()
    this.approveAndSend()
  }

  dismissNudge(event) {
    if (event) event.preventDefault()
    this.hideNudge()
    if (this.hasBodyInputTarget) this.bodyInputTarget.focus()
  }

  postJson(url, body) {
    const csrf = document.querySelector('meta[name="csrf-token"]')?.content || ""
    const ctl = new AbortController()
    const timer = setTimeout(() => ctl.abort(), 4500)
    return fetch(url, {
      method: "POST",
      headers: { "Content-Type": "application/json", "Accept": "application/json", "X-CSRF-Token": csrf },
      body: JSON.stringify(body),
      credentials: "same-origin",
      signal: ctl.signal
    }).then(r => r.json()).finally(() => clearTimeout(timer))
  }

  // ---- Shared scripture ---------------------------------------------------

  toggleVersePanel(event) {
    event.preventDefault()
    if (!this.hasVersePanelTarget) return

    const opening = this.versePanelTarget.classList.contains("hidden")
    this.versePanelTarget.classList.toggle("hidden", !opening)
    if (opening && this.hasVerseInputTarget) {
      // Prefill with whatever verse is already attached, then focus.
      this.verseInputTarget.value = this.hasScriptureFieldTarget ? this.scriptureFieldTarget.value : ""
      this.verseInputTarget.focus()
    }
  }

  verseKeydown(event) {
    if (event.key === "Enter") {
      event.preventDefault()
      this.attachVerse(event)
    } else if (event.key === "Escape") {
      this.versePanelTarget.classList.add("hidden")
    }
  }

  attachVerse(event) {
    if (event) event.preventDefault()
    if (!this.hasVerseInputTarget || !this.hasScriptureFieldTarget) return

    const ref = this.verseInputTarget.value.trim()
    if (!ref) {
      this.clearVerse()
      return
    }

    this.scriptureFieldTarget.value = ref
    if (this.hasScriptureLabelTarget) this.scriptureLabelTarget.textContent = ref
    if (this.hasScripturePreviewTarget) this.scripturePreviewTarget.classList.remove("hidden")
    if (this.hasVersePanelTarget) this.versePanelTarget.classList.add("hidden")
    this.syncTrailingAction()
  }

  clearVerse(event) {
    if (event) event.preventDefault()
    if (this.hasScriptureFieldTarget) this.scriptureFieldTarget.value = ""
    if (this.hasScripturePreviewTarget) this.scripturePreviewTarget.classList.add("hidden")
    if (this.hasVerseInputTarget) this.verseInputTarget.value = ""
    this.syncTrailingAction()
  }

  // ---- Image previews -----------------------------------------------------

  previewImages() {
    if (!this.hasPreviewsTarget || !this.hasImageInputTarget) return
    const files = Array.from(this.imageInputTarget.files || [])
    if (!files.length) {
      this.previewsTarget.classList.add("hidden")
      this.previewsTarget.innerHTML = ""
      return
    }

    this.previewsTarget.classList.remove("hidden")
    this.previewsTarget.innerHTML = files
      .slice(0, 4)
      .map(f => `<div class="dm-preview"><img src="${URL.createObjectURL(f)}" alt=""></div>`)
      .join("")
    this.syncTrailingAction()
  }

  // ---- Documents ----------------------------------------------------------

  // Name and size of each chosen file; too many or too big is said up front.
  previewDocuments() {
    if (!this.hasDocumentPreviewsTarget || !this.hasDocumentInputTarget) return
    const files = Array.from(this.documentInputTarget.files || [])
    const box = this.documentPreviewsTarget
    box.replaceChildren()
    box.classList.toggle("hidden", files.length === 0)

    const tooBig = files.filter(f => f.size > 10 * 1024 * 1024)
    if (files.length > 3 || tooBig.length) {
      const warn = Object.assign(document.createElement("p"), { className: "msg-doc-warning" })
      warn.textContent = files.length > 3 ? "Up to 3 documents at a time." : `${tooBig[0].name} is over 10 MB.`
      box.append(warn)
    }
    files.slice(0, 3).forEach(file => {
      const chip = Object.assign(document.createElement("div"), { className: "msg-doc-chip" })
      const name = Object.assign(document.createElement("span"), { className: "msg-doc-chip-name", textContent: file.name })
      const size = Object.assign(document.createElement("span"), { className: "msg-doc-chip-size", textContent: this.humanSize(file.size) })
      chip.append(name, size)
      box.append(chip)
    })
    const clear = Object.assign(document.createElement("button"), { type: "button", className: "msg-doc-clear", textContent: "Remove" })
    clear.addEventListener("click", () => { this.documentInputTarget.value = ""; this.previewDocuments() })
    if (files.length) box.append(clear)
    this.syncTrailingAction()
  }

  humanSize(bytes) {
    return bytes >= 1048576 ? `${(bytes / 1048576).toFixed(1)} MB` : `${Math.max(1, Math.round(bytes / 1024))} KB`
  }

  // ---- Voice notes --------------------------------------------------------

  async toggleRecord(event) {
    event.preventDefault()
    if (this.recording) {
      this.stopRecording()
    } else {
      await this.startRecording()
    }
  }

  async startRecording() {
    if (!navigator.mediaDevices || !window.MediaRecorder) {
      alert("Voice notes aren't supported in this browser.")
      return
    }

    try {
      this.stream = await navigator.mediaDevices.getUserMedia({ audio: true })
    } catch (e) {
      alert("Microphone access denied.")
      return
    }

    this.chunks = []
    this.recording = true
    this.recordStart = Date.now()

    const mimeType = MediaRecorder.isTypeSupported("audio/webm;codecs=opus") ? "audio/webm;codecs=opus" : "audio/webm"
    this.recorder = new MediaRecorder(this.stream, { mimeType })

    this.recorder.ondataavailable = (e) => { if (e.data && e.data.size) this.chunks.push(e.data) }
    this.recorder.onstop = () => this.finalizeRecording(mimeType)
    this.recorder.start()

    this.recordBtnTarget.classList.add("is-recording")
    this.micHTML ??= this.recordBtnTarget.innerHTML
    this.recordBtnTarget.innerHTML = '<svg class="h-5 w-5" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><rect x="6" y="6" width="12" height="12" rx="2"/></svg>'
    this.recordBtnTarget.title = "Stop recording"

    // A clear "Recording 0:07" bar with Stop / Cancel, instead of just a red icon.
    this.cancelled = false
    this.element.classList.add("is-recording")
    if (this.hasRecordingBarTarget) this.recordingBarTarget.classList.remove("hidden")
    this.tickTimer()
    this.ticker = setInterval(() => this.tickTimer(), 250)

    // Auto-stop at 2 minutes so a forgotten recorder can't run forever.
    this.autoStop = setTimeout(() => this.stopRecording(), 120_000)
  }

  tickTimer() {
    if (!this.hasRecordingTimeTarget) return
    const s = Math.floor((Date.now() - this.recordStart) / 1000)
    this.recordingTimeTarget.textContent = `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`
  }

  stopRecordingClick(event) {
    event.preventDefault()
    this.stopRecording()
  }

  cancelRecording(event) {
    event.preventDefault()
    this.cancelled = true
    this.stopRecording()
  }

  stopRecording() {
    if (!this.recorder || this.recorder.state === "inactive") return
    this.recorder.stop()
    this.recording = false
    if (this.autoStop) { clearTimeout(this.autoStop); this.autoStop = null }
    if (this.ticker) { clearInterval(this.ticker); this.ticker = null }
    this.element.classList.remove("is-recording")
    if (this.hasRecordingBarTarget) this.recordingBarTarget.classList.add("hidden")
    this.recordBtnTarget.classList.remove("is-recording")
    if (this.micHTML) this.recordBtnTarget.innerHTML = this.micHTML
    this.recordBtnTarget.title = "Record voice note"
  }

  finalizeRecording(mimeType) {
    if (this.stream) {
      this.stream.getTracks().forEach(t => t.stop())
      this.stream = null
    }
    if (this.cancelled || !this.chunks.length) { this.chunks = []; return }

    const blob  = new Blob(this.chunks, { type: mimeType })
    const ext   = mimeType.includes("webm") ? "webm" : "ogg"
    const file  = new File([blob], `voice-${Date.now()}.${ext}`, { type: mimeType })
    const seconds = Math.max(1, Math.round((Date.now() - this.recordStart) / 1000))

    if (this.hasVoiceFieldTarget) {
      // The hidden field is a real <input type="hidden"> — replace it with
      // a transient <input type="file"> carrying our blob so Rails picks
      // it up as voice_note on submit.
      const fileInput = document.createElement("input")
      fileInput.type = "file"
      fileInput.name = this.voiceFieldTarget.name
      fileInput.style.display = "none"
      const dt = new DataTransfer()
      dt.items.add(file)
      fileInput.files = dt.files
      this.voiceFieldTarget.replaceWith(fileInput)
      fileInput.setAttribute("data-dm-composer-target", "voiceField")
    }

    if (this.hasVoicePreviewTarget) {
      this.voicePreviewTarget.classList.remove("hidden")
      if (this.hasVoiceLengthTarget) this.voiceLengthTarget.textContent = `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, "0")}`
      // Let people listen before they send.
      if (this.hasVoiceAudioTarget) {
        if (this.voiceUrl) URL.revokeObjectURL(this.voiceUrl)
        this.voiceUrl = URL.createObjectURL(blob)
        this.voiceAudioTarget.src = this.voiceUrl
      }
    }
    this.syncTrailingAction()
  }

  clearVoice(event) {
    event.preventDefault()
    if (this.hasVoicePreviewTarget) this.voicePreviewTarget.classList.add("hidden")
    if (this.hasVoiceAudioTarget) { this.voiceAudioTarget.pause(); this.voiceAudioTarget.removeAttribute("src") }
    if (this.voiceUrl) { URL.revokeObjectURL(this.voiceUrl); this.voiceUrl = null }
    if (this.hasVoiceFieldTarget) {
      const hidden = document.createElement("input")
      hidden.type  = "hidden"
      hidden.name  = this.voiceFieldTarget.name
      hidden.value = ""
      this.voiceFieldTarget.replaceWith(hidden)
      hidden.setAttribute("data-dm-composer-target", "voiceField")
    }
    this.syncTrailingAction()
  }
}
