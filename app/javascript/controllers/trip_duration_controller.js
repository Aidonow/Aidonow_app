import { Controller } from "@hotwired/stimulus"

// Shows "2 days, 1 night" under the departure / return fields
export default class extends Controller {
  static targets = ["from", "to", "summary"]

  connect() { this.update() }

  update() {
    const from = new Date(this.fromTarget.value)
    const to = new Date(this.toTarget.value)
    if (isNaN(from) || isNaN(to) || to < from) {
      this.summaryTarget.hidden = true
      return
    }
    const day = (d) => Date.UTC(d.getFullYear(), d.getMonth(), d.getDate())
    const days = Math.round((day(to) - day(from)) / 86400000) + 1
    const nights = days - 1
    const plural = (n, word) => `${n} ${word}${n > 1 ? "s" : ""}`
    this.summaryTarget.textContent = nights > 0 ? `${plural(days, "day")}, ${plural(nights, "night")}` : "Day trip"
    this.summaryTarget.hidden = false
  }
}
