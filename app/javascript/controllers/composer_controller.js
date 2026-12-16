import { Controller } from "@hotwired/stimulus"

// Collapsed-first comment composer.
// Click the placeholder row → expanded form appears, focus jumps in.
// Cancel → collapse back.
// On phones the box is a bar pinned above the site's bottom menu
// (comment_dock.css); this keeps it sitting exactly on top of that menu.
export default class extends Controller {
  static targets = ["collapsed", "expanded"]

  connect() {
    this.fit = () => {
      const nav = document.querySelector(".fc-bottom-nav")
      const shown = nav && getComputedStyle(nav).display !== "none"
      const box = shown ? nav.getBoundingClientRect() : null
      // The round Breathe button stands up above the menu; the bar's words
      // sit above it too.
      const top = shown ? Math.min(box.top, ...Array.from(nav.querySelectorAll("*")).map((el) => el.getBoundingClientRect().top)) : 0
      this.element.style.setProperty("--cd-nav", Math.round(shown ? box.height : 0) + "px")
      this.element.style.setProperty("--cd-lift", Math.round(shown ? Math.max(0, box.top - top) : 0) + "px")
    }
    this.fit()
    window.addEventListener("resize", this.fit)
  }

  disconnect() {
    window.removeEventListener("resize", this.fit)
  }

  expand(event) {
    if (event) event.preventDefault()
    if (this.hasCollapsedTarget) this.collapsedTarget.classList.add("hidden")
    if (this.hasExpandedTarget) this.expandedTarget.classList.remove("hidden")
    requestAnimationFrame(() => {
      const editor = this.element.querySelector("trix-editor")
      if (editor) editor.focus()
    })
  }

  collapse(event) {
    if (event) event.preventDefault()
    if (this.hasExpandedTarget) this.expandedTarget.classList.add("hidden")
    if (this.hasCollapsedTarget) this.collapsedTarget.classList.remove("hidden")
  }
}
