import { Controller } from "@hotwired/stimulus"

// The theme and text-size picker in a community's side menu. Tapping one
// changes the workspace at once (a class on .csl), then saves the choice
// quietly so it is there next time and on other devices. If saving fails,
// the look stays for this visit and nothing else breaks.
export default class extends Controller {
  static targets = ["swatch", "size", "name"]

  pick(event) {
    const button = event.submitter
    if (!button?.value) return
    event.preventDefault()

    const sizing = button.name === "text_size"
    this.wear(sizing ? "is-text-" : "is-theme-", button.value)
    const group = sizing ? this.sizeTargets : this.swatchTargets
    group.forEach((option) => {
      const on = option === button
      option.classList.toggle("is-on", on)
      option.setAttribute("aria-pressed", on)
    })
    if (!sizing) this.nameTarget.textContent = button.dataset.name

    const form = event.target
    const body = new FormData()
    body.set(button.name, button.value)
    body.set("_method", "patch")
    fetch(form.action, {
      method: "POST",
      body,
      headers: { Accept: "text/plain", "X-CSRF-Token": document.querySelector("meta[name='csrf-token']")?.content || "" },
      credentials: "same-origin"
    }).catch(() => {})
  }

  // Swap one is-<kind>-* class on the workspace for another.
  wear(prefix, value) {
    const shell = this.element.closest(".csl")
    if (!shell) return
    Array.from(shell.classList).forEach((name) => { if (name.startsWith(prefix)) shell.classList.remove(name) })
    shell.classList.add(prefix + value)
  }
}
