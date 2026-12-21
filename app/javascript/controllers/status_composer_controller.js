import { Controller } from "@hotwired/stimulus"
import { materializeEmojiPicker } from "../lazy_libs"

// New status, full screen like WhatsApp's: a text card (tap the palette for
// the next colour, T for the next font, or start from an idea) or a photo.
// Photos are made ready in the browser before upload: turned upright, scaled
// to at most 1440px and re-encoded (WebP, or JPEG where WebP can't be made),
// so a 12MP camera shot leaves the phone as a few hundred KB. The server
// re-encodes again and drops every bit of metadata (StatusImage).
const MAX_SIDE = 1440
const QUALITY = 0.85

export default class extends Controller {
  static targets = [ "form", "kind", "card", "tab", "textPanel", "photoPanel", "preview", "text", "count",
                     "file", "photo", "dropEmpty", "photoNote", "caption", "audience", "community", "submit", "drop",
                     "emojiButton", "emojiPop", "photoBackdrop", "captionPreview", "trackKey", "trackStart", "songUrl", "musicLabel", "musicClear", "musicSheet",
                     "musicChip", "ideas", "fontButton",
                     "musicTab", "musicPanel", "startBox", "startLabel", "startRange", "songInput", "songNote",
                     "songStart", "songStartBox", "songStartLabel", "songStartRange" ]
  static values = { kind: String }

  connect() {
    document.documentElement.classList.add("stc-open") // full screen: the page behind doesn't scroll
    this.apply(this.kindValue || "text")
    this.restyle()
    this.typed()
  }

  // Photo: straight to the gallery (inside the tap, so the phone allows it).
  switch(event) {
    const kind = event.currentTarget.dataset.kind
    this.apply(kind)
    if (kind === "photo" && !this.fileTarget.files?.length) this.fileTarget.click()
    if (kind === "text") this.textTarget.focus({ preventScroll: true })
  }

  apply(kind) {
    this.kindValue = kind
    this.kindTarget.value = kind
    this.element.dataset.kind = kind
    const photo = kind === "photo"
    this.textPanelTarget.hidden = photo
    this.photoPanelTarget.hidden = !photo
    // Only the visible panel's fields are sent (both have a "body").
    this.textTarget.disabled = photo
    this.captionTarget.disabled = !photo
    this.fileTarget.disabled = !photo
    this.tabTargets.forEach(tab => tab.setAttribute("aria-selected", String(tab.dataset.kind === kind)))
    if (this.hasEmojiPopTarget) this.emojiPopTarget.hidden = true
  }

  typed() {
    const length = this.textTarget.value.length
    this.countTarget.textContent = `${length}/${this.textTarget.maxLength}`
    // Long statuses get smaller type so they still fit the card.
    const size = length > 450 ? "xxs" : length > 300 ? "xs" : length > 180 ? "s" : length > 90 ? "m" : "l"
    this.previewTarget.dataset.size = size
    this.element.classList.toggle("has-text", length > 0) // the ideas make way once you type
  }

  restyle() {
    const bg = this.formTarget.querySelector("input[name='status[background]']:checked")?.value || "evergreen"
    const font = this.formTarget.querySelector("input[name='status[font]']:checked")?.value || "sans"
    this.previewTarget.dataset.stBg = bg
    this.previewTarget.dataset.font = font
    if (this.hasFontButtonTarget) this.fontButtonTarget.dataset.font = font
  }

  nextBackground() { this.cycle("status[background]") }
  nextFont() { this.cycle("status[font]") }

  // Tick the next radio in the group (wrapping round) and repaint.
  cycle(name) {
    const radios = [ ...this.formTarget.querySelectorAll(`input[name='${name}']`) ]
    const at = radios.findIndex(r => r.checked)
    radios[(at + 1) % radios.length].checked = true
    this.restyle()
  }

  useCard(event) {
    const { card, bg, font, text } = event.currentTarget.dataset
    this.apply("text")
    this.cardTarget.value = card
    this.check(`input[name='status[background]'][value='${bg}']`)
    this.check(`input[name='status[font]'][value='${font}']`)
    this.textTarget.value = text
    this.restyle()
    this.typed()
    this.textTarget.focus({ preventScroll: true })
    const end = this.textTarget.value.length
    this.textTarget.setSelectionRange(end, end)
  }

  check(selector) {
    const input = this.formTarget.querySelector(selector)
    if (input) input.checked = true
  }

  audienceChanged() {
    if (!this.hasCommunityTarget) return
    this.communityTarget.hidden = this.audienceTarget.value !== "community"
  }

  async picked() {
    const file = this.fileTarget.files?.[0]
    if (!file) return
    this.submitTarget.disabled = true
    this.photoNoteTarget.textContent = "Getting your photo ready…"
    try {
      const ready = await this.prepare(file)
      if (ready !== file) {
        const transfer = new DataTransfer()
        transfer.items.add(ready)
        this.fileTarget.files = transfer.files
      }
      this.showPreview(ready)
      this.photoNoteTarget.textContent = ""
    } catch (_) {
      this.showPreview(file)
      this.photoNoteTarget.textContent = ""
    } finally {
      this.submitTarget.disabled = false
    }
  }

  showPreview(file) {
    if (this.previewUrl) URL.revokeObjectURL(this.previewUrl)
    this.previewUrl = URL.createObjectURL(file)
    this.photoTarget.src = this.previewUrl
    this.photoTarget.hidden = false
    // As the viewer shows it: on a blurred copy of itself, filling the frame
    // when it's about phone-shaped (status_viewer_controller#fitPhoto).
    this.photoBackdropTarget.src = this.previewUrl
    this.photoBackdropTarget.hidden = false
    this.photoTarget.onload = () => {
      const ratio = (this.photoTarget.naturalWidth / this.photoTarget.naturalHeight) / (9 / 16)
      this.dropTarget.classList.toggle("is-fill", ratio > 0.85 && ratio < 1.25)
    }
    this.captionTyped()
    this.dropEmptyTarget.hidden = true
    this.dropTarget.classList.add("has-photo")
  }

  // Upright, at most MAX_SIDE, WebP (JPEG where the browser can't make WebP).
  async prepare(file) {
    if (!file.type?.startsWith("image/") || file.type === "image/gif") return file
    let bitmap
    try {
      bitmap = await createImageBitmap(file, { imageOrientation: "from-image" })
    } catch (_) {
      return file // e.g. HEIC on a browser that can't draw it: the server converts it
    }
    const scale = Math.min(1, MAX_SIDE / Math.max(bitmap.width, bitmap.height))
    const canvas = document.createElement("canvas")
    canvas.width = Math.round(bitmap.width * scale)
    canvas.height = Math.round(bitmap.height * scale)
    const ctx = canvas.getContext("2d")
    ctx.imageSmoothingQuality = "high"
    ctx.drawImage(bitmap, 0, 0, canvas.width, canvas.height)
    bitmap.close?.()
    let blob = await new Promise(resolve => canvas.toBlob(resolve, "image/webp", QUALITY))
    if (!blob || blob.type !== "image/webp") blob = await new Promise(resolve => canvas.toBlob(resolve, "image/jpeg", QUALITY))
    if (!blob) return file
    if (scale === 1 && blob.size >= file.size && /^image\/(jpeg|webp)$/.test(file.type)) return file
    const ext = blob.type === "image/webp" ? "webp" : "jpg"
    return new File([ blob ], `status.${ext}`, { type: blob.type, lastModified: Date.now() })
  }

  submit(event) {
    if (this.kindValue === "photo" && !this.fileTarget.files?.length) {
      event.preventDefault()
      this.photoNoteTarget.textContent = "Choose a photo first."
      return
    }
    if (this.kindValue === "text" && !this.textTarget.value.trim()) {
      event.preventDefault()
      this.textTarget.focus()
      return
    }
    this.stopPreview()
    this.submitTarget.disabled = true
    this.submitTarget.classList.add("is-sending")
  }

  // ── Emoji (the shared picker; its emoji data loads only when first opened) ──

  toggleEmoji(event) {
    event.preventDefault()
    const button = event.currentTarget
    const field = button.dataset.field === "caption" ? this.captionTarget : this.textTarget
    const opening = this.emojiPopTarget.hidden || this.emojiField !== field
    if (opening) {
      const picker = materializeEmojiPicker(this.emojiPopTarget)
      if (picker && !picker.dataset.wired) {
        picker.dataset.wired = "1"
        picker.addEventListener("emoji-click", (e) => this.insertEmoji(e.detail.unicode))
      }
      this.emojiField = field
      this.caret = [ field.selectionStart ?? field.value.length, field.selectionEnd ?? field.value.length ]
      // Under the field it's for, so it never hides behind the phone keyboard.
      const anchor = field === this.captionTarget ? this.captionTarget.closest(".st-caption-row") : this.element.querySelector(".st-swatches")
      anchor.after(this.emojiPopTarget)
    }
    this.emojiPopTarget.hidden = !opening
    this.emojiButtonTargets.forEach(b => b.setAttribute("aria-expanded", String(opening && b === button)))
  }

  insertEmoji(emoji) {
    const field = this.emojiField || this.textTarget
    if (!emoji || field.disabled) return
    const [ start, end ] = this.caret || [ field.selectionStart ?? field.value.length, field.selectionEnd ?? field.value.length ]
    const next = field.value.slice(0, start) + emoji + field.value.slice(end)
    if (next.length > field.maxLength) return
    field.value = next
    const at = start + emoji.length
    this.caret = [ at, at ]
    field.setSelectionRange(at, at)
    if (field === this.textTarget) this.typed()
    else this.captionTyped()
  }

  captionTyped() {
    const text = this.captionTarget.value.trim()
    this.captionPreviewTarget.textContent = text
    this.captionPreviewTarget.hidden = !text || this.photoTarget.hidden
  }

  // ── Music ──

  openMusic() {
    if (typeof this.musicSheetTarget.showModal === "function") this.musicSheetTarget.showModal()
    else this.musicSheetTarget.setAttribute("open", "")
  }

  closeMusic() {
    this.stopPreview()
    if (this.songInputTarget.value.trim() && !this.trackKeyTarget.value) this.useSong()
    if (typeof this.musicSheetTarget.close === "function") this.musicSheetTarget.close()
    else this.musicSheetTarget.removeAttribute("open")
  }

  musicTab(event) {
    const tab = event.currentTarget.dataset.musicTab
    this.musicTabTargets.forEach(t => t.setAttribute("aria-selected", String(t.dataset.musicTab === tab)))
    this.musicPanelTargets.forEach(p => { p.hidden = p.dataset.musicPanel !== tab })
  }

  pickTrack(event) {
    const btn = event.currentTarget
    const same = this.trackKeyTarget.value === btn.dataset.key
    this.trackKeyTarget.value = btn.dataset.key
    this.songUrlTarget.value = ""
    this.songInputTarget.value = ""
    this.element.querySelectorAll(".st-track").forEach(b => b.setAttribute("aria-pressed", String(b === btn)))
    this.startBoxTarget.hidden = false
    this.startRangeTarget.max = Math.max(0, Math.floor(Number(btn.dataset.seconds) - 15))
    if (!same) { this.startRangeTarget.value = 0; this.startChanged() }
    this.musicLabelTarget.textContent = btn.dataset.title
    this.musicChipTarget.hidden = false
    this.preview(btn.dataset.url)
  }

  startChanged() {
    const at = Number(this.startRangeTarget.value) || 0
    this.trackStartTarget.value = at
    this.startLabelTarget.textContent = `${at}s`
    if (this.audio) { this.audio.currentTime = at }
  }

  preview(url) {
    this.stopPreview()
    this.audio = new Audio(url)
    this.audio.loop = true
    this.audio.currentTime = Number(this.trackStartTarget.value) || 0
    this.audio.play().catch(() => {})
  }

  stopPreview() {
    if (!this.audio) return
    this.audio.pause()
    this.audio = null
  }

  songTyped() {
    const value = this.songInputTarget.value.trim()
    const ok = !value || /^https:\/\/(open\.spotify\.com|music\.apple\.com|(www\.|m\.|music\.)?youtube\.com|youtu\.be|(www\.)?audiomack\.com)\//i.test(value)
    this.songNoteTarget.textContent = ok ? "" : "Use a Spotify, Apple Music, YouTube or Audiomack link."
    if (ok && value) this.useSong()
    const youtube = ok && /youtube\.com|youtu\.be/i.test(value)
    this.songStartBoxTarget.hidden = !youtube
    if (youtube) {
      const t = startFromLink(value)
      if (t !== null) { this.songStartRangeTarget.value = Math.min(t, Number(this.songStartRangeTarget.max)); this.songStartChanged() }
    }
  }

  songStartChanged() {
    const at = Number(this.songStartRangeTarget.value) || 0
    this.songStartTarget.value = at
    this.songStartLabelTarget.textContent = `${Math.floor(at / 60)}:${String(at % 60).padStart(2, "0")}`
  }

  useSong() {
    const value = this.songInputTarget.value.trim()
    this.songUrlTarget.value = value
    this.trackKeyTarget.value = ""
    this.startBoxTarget.hidden = true
    this.element.querySelectorAll(".st-track").forEach(b => b.setAttribute("aria-pressed", "false"))
    this.musicLabelTarget.textContent = value ? "Song link added" : "Add music"
    this.musicChipTarget.hidden = !value
  }

  clearMusic() {
    this.stopPreview()
    this.trackKeyTarget.value = ""
    this.trackStartTarget.value = 0
    this.songUrlTarget.value = ""
    this.songInputTarget.value = ""
    this.songStartTarget.value = 0
    this.songStartBoxTarget.hidden = true
    this.startBoxTarget.hidden = true
    this.element.querySelectorAll(".st-track").forEach(b => b.setAttribute("aria-pressed", "false"))
    this.musicLabelTarget.textContent = "Add music"
    this.musicChipTarget.hidden = true
  }

  disconnect() {
    document.documentElement.classList.remove("stc-open")
    this.stopPreview()
    if (this.previewUrl) URL.revokeObjectURL(this.previewUrl)
  }
}

// Seconds from a YouTube link's ?t= / &start= ("90", "1m30s", "1:30"), else null.
export function startFromLink(link) {
  let raw = null
  try {
    const url = new URL(link)
    raw = url.searchParams.get("t") || url.searchParams.get("start") || new URLSearchParams(url.hash.slice(1)).get("t")
  } catch (_) { return null }
  if (!raw) return null
  const value = raw.trim().toLowerCase()
  if (/^\d+$/.test(value)) return Number(value)
  const hms = value.match(/^(?:(\d+)h)?(?:(\d+)m)?(?:(\d+)s)?$/)
  if (hms && (hms[1] || hms[2] || hms[3])) return Number(hms[1] || 0) * 3600 + Number(hms[2] || 0) * 60 + Number(hms[3] || 0)
  if (/^\d{1,2}(:\d{1,2}){1,2}$/.test(value)) return value.split(":").reduce((sum, part) => sum * 60 + Number(part), 0)
  return null
}
