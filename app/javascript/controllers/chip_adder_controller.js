import { Controller } from "@hotwired/stimulus"

// "+" chip: type a value, Enter adds it as a selected chip (from the <template>).
// A chip of the list removed with a long press (chip-jiggle) comes back, selected, when its name is typed.
export default class extends Controller {
  static targets = ["button", "form", "input", "template"]
  static values = { max: Number }

  connect() { this.removed = [] }

  // chip-jiggle removed a chip: keep the list's own, forget the typed ones
  stash({ detail: { chip } }) {
    if (!("custom" in chip.dataset)) this.removed.push(chip)
  }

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

    const existing = [...this.element.querySelectorAll(".chip-option")].find((chip) => same(chip, value))
    if (existing) {
      existing.animate([{ transform: "scale(1.12)" }, { transform: "scale(1)" }], 250)
      return this.close()
    }
    const back = this.removed.find((chip) => same(chip, value))
    if (back) {
      this.removed.splice(this.removed.indexOf(back), 1)
      const box = back.querySelector("input[type=checkbox]")
      if (box) box.checked = true
      this.buttonTarget.before(back)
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
    chip.dataset.removable = "" // long press shows a cross (chip-jiggle)
    this.buttonTarget.before(chip)
    this.close()
  }
}

// "🌳 Nature" matches "nature": the emoji in front doesn't count
const same = (chip, value) =>
  chip.textContent.trim().replace(/^[^\p{L}\p{N}]+/u, "").toLowerCase() === value.toLowerCase()

const escape = (text) =>
  text.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c])
