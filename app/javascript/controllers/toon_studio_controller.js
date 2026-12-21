import { Controller } from "@hotwired/stimulus"

// Toons studio form: picking a series fills in its next episode number.
export default class extends Controller {
  static targets = [ "episode" ]
  static values = { next: Object }

  pickSeries(event) {
    const next = this.nextValue[event.target.value]
    if (next) this.episodeTarget.value = next
  }
}
