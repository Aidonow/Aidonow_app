import { Controller } from "@hotwired/stimulus"

// "+" chip: type a value, Enter adds it as a selected chip (from the <template>).
export default class extends Controller {
  static targets = ["button", "form", "input", "template"]
  static values = { max: Number }

  open() {
    this.buttonTarget.hidden = true
    this.formTarget.hidden = false
    this.inputTarget.focus()
  }

  close() {
    this.inputTarget.value = ""
    this.formTarget.hidden = true
    this.buttonTarget.hidden = false
  }

  key(event) {
    this.inputTarget.setCustomValidity("")
    if (event.key === "Enter") { event.preventDefault(); this.add() } // don't submit the whole form
    if (event.key === "Escape") { event.preventDefault(); this.close() }
  }

  add(event) {
    event?.preventDefault()
    const value = this.inputTarget.value.replace(/[\[\]]/g, "").trim().replace(/\s+/g, " ")
    if (!value) return this.close()

    const existing = [...this.element.querySelectorAll(".chip-option")]
      .find((chip) => chip.textContent.replace("✨", "").trim().toLowerCase() === value.toLowerCase())
    if (existing) {
      existing.animate([{ transform: "scale(1.12)" }, { transform: "scale(1)" }], 250)
      return this.close()
    }
    if (this.element.querySelectorAll("[data-custom]").length >= this.maxValue) {
      this.inputTarget.setCustomValidity(`${this.maxValue} extras maximum`)
      this.inputTarget.reportValidity()
      return
    }

    const id = `custom_${Date.now()}`
    const html = this.templateTarget.innerHTML.replaceAll("__VALUE__", escape(value)).replaceAll("__ID__", id)
    const chip = document.createRange().createContextualFragment(html).firstElementChild
    chip.dataset.custom = ""
    this.buttonTarget.before(chip)
    this.close()
  }
}

const escape = (text) =>
  text.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c])
