import { Controller } from "@hotwired/stimulus"

// Reports this device's time zone (e.g. "America/Chicago") when it differs
// from the one we have saved. Works the same inside the iOS and Android apps.
export default class extends Controller {
  static values = { current: String, url: String }

  connect() {
    const zone = this.deviceZone()
    if (!zone || zone === this.currentValue) return
    if (sessionStorage.getItem("brTimeZoneSent") === zone) return

    sessionStorage.setItem("brTimeZoneSent", zone)
    fetch(this.urlValue, {
      method: "PATCH",
      credentials: "same-origin",
      headers: {
        "Content-Type": "application/json",
        "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]')?.content || ""
      },
      body: JSON.stringify({ time_zone: zone })
    }).catch(() => sessionStorage.removeItem("brTimeZoneSent"))
  }

  deviceZone() {
    try {
      return Intl.DateTimeFormat().resolvedOptions().timeZone || null
    } catch {
      return null
    }
  }
}
