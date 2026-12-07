import { Controller } from "@hotwired/stimulus"

// Food chip: tap = "I like", tap again = no opinion
export default class extends Controller {
  static targets = ["input", "chip"]

  connect() { this.render() }

  toggle() {
    this.inputTarget.value = this.inputTarget.value === "like" ? "" : "like"
    this.render()
  }

  render() {
    const liked = this.inputTarget.value === "like"
    this.chipTarget.classList.toggle("chip-sun", liked)
    this.chipTarget.setAttribute("aria-pressed", liked)
  }
}
