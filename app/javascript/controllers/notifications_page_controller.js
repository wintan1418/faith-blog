import { Controller } from "@hotwired/stimulus"

// Alerts page: reflect reads right away instead of after a reload.
// Tapping an alert marks it read on the server as it opens, and "Mark all
// read" posts in the background; this updates the rows, the "N new updates"
// line and the bell badges at the same moment, so nothing looks stale.
export default class extends Controller {
  static targets = ["row", "sub", "markAll"]

  open(event) {
    const row = event.currentTarget.closest("[data-notifications-page-target='row']")
    if (!row || !row.classList.contains("is-unread")) return
    this.markRead(row)
    this.setUnread(this.unreadCount())
    this.badge({ notificationsBy: -1 })
  }

  markAll() {
    this.rowTargets.forEach(row => this.markRead(row))
    this.setUnread(0)
    this.badge({ notifications: 0 })
    if (this.hasMarkAllTarget) this.markAllTarget.style.display = "none"
  }

  markRead(row) {
    row.classList.remove("is-unread")
    row.querySelector(".alr-dot")?.remove()
  }

  unreadCount() {
    return this.rowTargets.filter(row => row.classList.contains("is-unread")).length
  }

  setUnread(count) {
    if (this.hasSubTarget) {
      this.subTarget.textContent = count > 0
        ? `${count} new update${count === 1 ? "" : "s"} waiting for you.`
        : "You're all caught up."
    }
    if (count === 0 && this.hasMarkAllTarget) this.markAllTarget.style.display = "none"
  }

  // The bell's count everywhere it shows, and the number the apps read for
  // their tab badge (live_badges_controller). The alerts on this page are only
  // one page of them, so the count is changed, not recounted from the rows.
  badge(detail) {
    window.dispatchEvent(new CustomEvent("badges:update", { detail }))
  }
}
