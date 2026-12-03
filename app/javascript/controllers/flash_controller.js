import { Controller } from "@hotwired/stimulus"

// A pop-up message (shared/_flashes) that hides by itself after a few seconds.
// It can still be closed right away with ✕ (Bootstrap's data-bs-dismiss).
export default class extends Controller {
  static values = { delay: { type: Number, default: 4000 } }

  connect() {
    this.timer = setTimeout(() => this.hide(), this.delayValue)
  }

  disconnect() {
    clearTimeout(this.timer)
  }

  hide() {
    this.element.classList.remove("show") // Bootstrap's fade
    setTimeout(() => this.element.remove(), 200)
  }
}
