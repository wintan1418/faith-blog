import { Controller } from "@hotwired/stimulus"

// Notifications popover dialog. The bell button toggles it.
// On open, points the inner turbo-frame at /notifications/popover so
// the panel is fetched fresh each time (and notifications get marked
// read server-side as a side effect of the GET).
export default class extends Controller {
  static targets = ["dialog"]

  open(event) {
    if (event) event.preventDefault()
    if (!this.hasDialogTarget) return

    const frame = this.dialogTarget.querySelector("turbo-frame#notifications_panel")
    if (frame) frame.src = "/notifications/popover"

    if (typeof this.dialogTarget.showModal === "function") {
      this.dialogTarget.open || this.dialogTarget.showModal()
    } else {
      this.dialogTarget.setAttribute("open", "")
    }
    // Opening the panel marks every alert read on the server, so the bell's
    // count goes now (live_badges_controller), not on the next page.
    window.dispatchEvent(new CustomEvent("badges:update", { detail: { notifications: 0 } }))
  }

  close(event) {
    if (event) event.preventDefault()
    if (typeof this.dialogTarget.close === "function") {
      this.dialogTarget.close()
    } else {
      this.dialogTarget.removeAttribute("open")
    }
  }

  backdropClick(event) {
    if (event.target === this.dialogTarget) this.close()
  }

  // Leaving the page with the dialog open must not leave it stuck open in the snapshot.
  disconnect() {
    if (this.hasDialogTarget && this.dialogTarget.open) this.dialogTarget.close?.()
  }
}
