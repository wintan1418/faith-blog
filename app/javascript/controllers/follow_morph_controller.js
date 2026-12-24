import { Controller } from "@hotwired/stimulus"

// Follow / Following (users/_follow_actions): the button squeezes into a
// circle the moment it is tapped, and the reply's new button springs back
// out into a pill (follow_morph.css). This only adds classes and the
// button's height, which the circle is measured from.
export default class extends Controller {
  connect() {
    this.measure()
  }

  press() {
    const button = this.button
    if (!button) return

    this.measure()
    button.classList.add("is-pressing")
    button.setAttribute("aria-busy", "true")
  }

  // A failed request leaves the old button: let it go back to normal.
  release() {
    const button = this.button
    if (!button) return

    button.classList.remove("is-pressing")
    button.removeAttribute("aria-busy")
  }

  measure() {
    const button = this.button
    if (button && button.offsetHeight) this.element.style.setProperty("--fmo-h", `${button.offsetHeight}px`)
  }

  get button() {
    return this.element.querySelector("button")
  }
}
