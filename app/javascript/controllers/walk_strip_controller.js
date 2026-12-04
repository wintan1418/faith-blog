import { Controller } from "@hotwired/stimulus"

// "Your walk" strip on the phone feed: folded to one line by default (so the
// posts come first) and remembers on this device when it was opened. Storage
// can be missing (private windows, some WebViews), so every read and write is
// guarded and the strip simply stays folded.
const KEY = "brethreign:walk-strip-open"

export default class extends Controller {
  connect() {
    try {
      if (window.localStorage.getItem(KEY) === "1") this.element.open = true
    } catch { /* storage unavailable: stay folded */ }
  }

  remember() {
    try {
      if (this.element.open) window.localStorage.setItem(KEY, "1")
      else window.localStorage.removeItem(KEY)
    } catch { /* ignore */ }
  }
}
