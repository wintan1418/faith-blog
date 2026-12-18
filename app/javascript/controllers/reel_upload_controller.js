import { Controller } from "@hotwired/stimulus"
import { DirectUpload } from "@rails/activestorage"

// Post a reel: the video goes from the phone straight to storage (Cloudflare
// R2), so our server never carries the file, with a progress bar. If that
// can't happen (storage refuses the browser, an old browser), the form is
// sent the ordinary way, through our server, so posting always works.
export default class extends Controller {
  static targets = ["file", "submit", "progress", "bar", "label"]
  static values = { url: String, maxBytes: Number }

  submit(event) {
    if (this.sendingPlain) return
    const file = this.fileTarget.files[0]
    if (!file) return
    event.preventDefault()
    if (this.maxBytesValue && file.size > this.maxBytesValue) {
      this.say(`That video is over ${Math.round(this.maxBytesValue / 1048576)} MB. Choose a shorter one.`)
      return
    }

    this.submitTarget.disabled = true
    this.progressTarget.hidden = false
    this.say("Uploading… 0%")
    const upload = new DirectUpload(file, this.urlValue, this)
    upload.create((error, blob) => {
      if (error) return this.sendPlain()
      const hidden = document.createElement("input")
      hidden.type = "hidden"
      hidden.name = this.fileTarget.name
      hidden.value = blob.signed_id
      this.element.append(hidden)
      this.fileTarget.removeAttribute("name") // don't send the file a second time
      this.say("Uploaded. Posting…")
      this.element.submit()
    })
  }

  // DirectUpload delegate: report progress while the file goes up.
  directUploadWillStoreFileWithXHR(request) {
    request.upload.addEventListener("progress", (event) => {
      if (!event.lengthComputable) return
      const percent = Math.round((event.loaded / event.total) * 100)
      this.barTarget.style.width = `${percent}%`
      this.say(`Uploading… ${percent}%`)
    })
  }

  sendPlain() {
    this.sendingPlain = true
    this.barTarget.style.width = "0%"
    this.say("Uploading… (this can take a minute)")
    this.element.submit()
  }

  say(text) {
    this.labelTarget.textContent = text
  }
}
