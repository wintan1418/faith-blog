import { Controller } from "@hotwired/stimulus"

// An event's times are typed in the person's own time zone. Before the form
// is sent, each one is also written as a moment in UTC, so the server keeps
// the true time and everyone else sees it in their own zone.
export default class extends Controller {
  static targets = ["local", "utc"]

  fill() {
    this.localTargets.forEach((field, index) => {
      const moment = field.value ? new Date(field.value) : null
      this.utcTargets[index].value = moment && !isNaN(moment) ? moment.toISOString() : ""
    })
  }
}
