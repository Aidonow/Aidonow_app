import { Controller } from "@hotwired/stimulus"

// Budget "+" chip, like Food and Interests: type an amount (grouped as "1 500 000"), pick a currency,
// Enter or Add → it becomes a selected chip "1 500 000 VND", a 4th choice next to $ / $$ / $$$.
// Tap that chip to change it; picking a $ chip removes it.
export default class extends Controller {
  static targets = ["button", "form", "amount", "currency", "amountField", "currencyField", "exactChip", "exactLabel"]

  open() {
    this.amountTarget.value = group(this.amountFieldTarget.value)
    if (this.currencyFieldTarget.value) this.currencyTarget.value = this.currencyFieldTarget.value
    this.buttonTarget.hidden = true
    this.exactChipTarget.hidden = true
    this.formTarget.hidden = false
    this.amountTarget.focus()
  }

  // Tapping the exact chip edits it (instead of just re-checking it)
  edit(event) {
    event.preventDefault()
    this.open()
  }

  close() {
    this.formTarget.hidden = true
    const exact = this.amountFieldTarget.value !== ""
    this.exactChipTarget.hidden = !exact
    this.buttonTarget.hidden = exact
  }

  key(event) {
    if (event.key === "Enter") { event.preventDefault(); this.add() } // don't submit the whole form
    if (event.key === "Escape") { event.preventDefault(); this.close() }
  }

  add() {
    const digits = this.amountTarget.value.replace(/\D/g, "")
    if (!digits || /^0+$/.test(digits)) return this.close()

    this.amountFieldTarget.value = digits
    this.currencyFieldTarget.value = this.currencyTarget.value
    this.exactLabelTarget.textContent = `${group(digits)} ${this.currencyTarget.value}`
    this.exactChipTarget.querySelector("input").checked = true // unselects the $ chips
    this.close()
  }

  // A $ chip was picked: the budget is that level, no exact amount any more
  pickLevel() {
    this.amountFieldTarget.value = ""
    this.currencyFieldTarget.value = ""
    this.close()
  }

  format() {
    const input = this.amountTarget
    const digitsBefore = input.value.slice(0, input.selectionStart).replace(/\D/g, "").length
    input.value = group(input.value.replace(/\D/g, "").slice(0, 10))

    // Keep the caret after the same digit
    let caret = 0
    for (let seen = 0; caret < input.value.length && seen < digitsBefore; caret++) {
      if (/\d/.test(input.value[caret])) seen++
    }
    input.setSelectionRange(caret, caret)
  }
}

const group = (digits) => String(digits).replace(/\B(?=(\d{3})+(?!\d))/g, " ")
