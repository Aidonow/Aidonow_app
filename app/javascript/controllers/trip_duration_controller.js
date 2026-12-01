import { Controller } from "@hotwired/stimulus"

// Combines the separate date / time inputs into the hidden datetime fields
// and shows "2 days, 1 night" under the departure / return fields
export default class extends Controller {
  static targets = ["from", "to", "fromDate", "fromTime", "toDate", "toTime",
                    "fromDateLabel", "fromTimeLabel", "toDateLabel", "toTimeLabel", "summary"]

  connect() { this.update() }

  update() {
    this.fromTarget.value = this.combine(this.fromDateTarget, this.fromTimeTarget)
    this.toTarget.value = this.combine(this.toDateTarget, this.toTimeTarget)
    this.renderLabels()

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

  // "2026-12-01" + "14:30" -> "2026-12-01T14:30"; time defaults to midnight
  combine(dateInput, timeInput) {
    if (!dateInput.value) return ""
    return `${dateInput.value}T${timeInput.value || "00:00"}`
  }

  // Desktop browsers only open the picker from the icon; open it on any click
  openPicker(event) {
    try { event.target.showPicker() } catch {}
  }

  // Shows "01/12/2026" / "14:30" in the bar, or a placeholder when empty
  renderLabels() {
    const show = (label, text, placeholder) => {
      label.textContent = text || placeholder
      label.classList.toggle("is-empty", !text)
    }
    for (const key of ["from", "to"]) {
      const date = this[`${key}DateTarget`].value
      const pretty = date && date.split("-").reverse().join("/")
      show(this[`${key}DateLabelTarget`], pretty, "dd/mm/yyyy")
      show(this[`${key}TimeLabelTarget`], this[`${key}TimeTarget`].value, "--:--")
    }
  }
}
