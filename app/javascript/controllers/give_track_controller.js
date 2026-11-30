import { Controller } from "@hotwired/stimulus"

// Counts what people copy or tap on the giving page (never the values):
// a "Copy" on the dollar account number arrives as event "copy", label
// "usd: Account number". Sent with sendBeacon so it never slows the copy.
export default class extends Controller {
  static values = { url: String }

  send({ params }) {
    if (!this.urlValue || !params.event) return
    const body = new FormData()
    body.append("event", params.event)
    body.append("label", params.label || "")
    const token = document.querySelector('meta[name="csrf-token"]')?.content
    if (token) body.append("authenticity_token", token)
    try {
      if (!navigator.sendBeacon?.(this.urlValue, body)) fetch(this.urlValue, { method: "POST", body, keepalive: true })
    } catch {}
  }
}
