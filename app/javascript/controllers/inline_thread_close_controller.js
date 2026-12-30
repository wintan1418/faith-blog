import { Controller } from "@hotwired/stimulus"

// The inline thread's close button: folds away the thread frame it names (data-frame-id).
export default class extends Controller {
  close() {
    document.getElementById(this.element.dataset.frameId)?.classList.add("is-closed")
  }
}
