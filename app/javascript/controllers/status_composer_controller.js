import { Controller } from "@hotwired/stimulus"

// New status: a text card (background, font, ready-made cards) or a photo.
// Photos are made ready in the browser before upload: turned upright, scaled
// to at most 1440px and re-encoded (WebP, or JPEG where WebP can't be made),
// so a 12MP camera shot leaves the phone as a few hundred KB. The server
// re-encodes again and drops every bit of metadata (StatusImage).
const MAX_SIDE = 1440
const QUALITY = 0.85

export default class extends Controller {
  static targets = [ "form", "kind", "card", "tab", "textPanel", "photoPanel", "preview", "text", "count",
                     "file", "photo", "dropEmpty", "photoNote", "caption", "audience", "community", "submit", "drop" ]
  static values = { kind: String, backgrounds: Object }

  connect() {
    this.apply(this.kindValue || "text")
    this.restyle()
    this.typed()
  }

  switch(event) {
    this.apply(event.currentTarget.dataset.kind)
  }

  apply(kind) {
    this.kindValue = kind
    this.kindTarget.value = kind
    const photo = kind === "photo"
    this.textPanelTarget.hidden = photo
    this.photoPanelTarget.hidden = !photo
    // Only the visible panel's fields are sent (both have a "body").
    this.textTarget.disabled = photo
    this.captionTarget.disabled = !photo
    this.fileTarget.disabled = !photo
    this.tabTargets.forEach(tab => tab.setAttribute("aria-selected", String(tab.dataset.kind === kind)))
  }

  typed() {
    const length = this.textTarget.value.length
    this.countTarget.textContent = `${length}/${this.textTarget.maxLength}`
    // Long statuses get smaller type so they still fit the card.
    const size = length > 180 ? "s" : length > 90 ? "m" : "l"
    this.previewTarget.dataset.size = size
  }

  restyle() {
    const bg = this.formTarget.querySelector("input[name='status[background]']:checked")?.value || "evergreen"
    const font = this.formTarget.querySelector("input[name='status[font]']:checked")?.value || "sans"
    const look = this.backgroundsValue[bg]
    if (look) {
      this.previewTarget.style.background = look.bg
      this.previewTarget.style.color = look.ink
    }
    this.previewTarget.dataset.font = font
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
    this.submitTarget.disabled = true
    this.submitTarget.textContent = "Sharing…"
  }

  disconnect() {
    if (this.previewUrl) URL.revokeObjectURL(this.previewUrl)
  }
}
