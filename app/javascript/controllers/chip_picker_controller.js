import { Controller } from "@hotwired/stimulus"

// A section's "+" (Food, Food & drinks, Activities): shows the rest of the list and a field for one that isn't in it.
// A picked or typed choice joins the visible chips, already selected (from the <template>).
// A click outside closes the panel.
export default class extends Controller {
  static targets = ["button", "panel", "options", "input", "template"]
  static values = { max: Number } // typed choices, in the closest [data-chip-picker-scope] (or this section)

  connect() {
    this.onOutside = (event) => {
      // a picked option or a removed chip is already out of the page: not an outside click
      if (this.panelTarget.hidden || !event.target.isConnected || this.element.contains(event.target)) return
      this.close()
    }
    document.addEventListener("click", this.onOutside)
  }

  disconnect() { document.removeEventListener("click", this.onOutside) }

  toggle() { this.panelTarget.hidden ? this.open() : this.close() }

  open() { this.show(true) }

  close() {
    this.inputTarget.value = ""
    this.inputTarget.setCustomValidity("")
    this.show(false)
  }

  show(open) {
    this.panelTarget.hidden = !open
    this.buttonTarget.setAttribute("aria-expanded", open)
    this.buttonTarget.classList.toggle("chip-add-open", open)
  }

  // A choice from the list
  pick(event) {
    const { key, emoji, name } = event.currentTarget.dataset
    event.currentTarget.remove()
    this.insert(key, emoji, name)
  }

  // Long press, then the cross (chip-jiggle): a choice of the list goes back to the panel, a typed one is gone
  restore({ detail: { chip } }) {
    if ("custom" in chip.dataset) return
    const { key, emoji = "", name } = chip.dataset
    const option = document.createElement("button")
    option.type = "button"
    option.className = "chip chip-pick"
    option.dataset.action = "chip-picker#pick"
    Object.assign(option.dataset, { key, emoji, name })
    option.innerHTML = `${emoji ? `<span class="emoji">${escape(emoji)}</span> ` : ""}${escape(name)}`
    this.optionsTarget.append(option)
  }

  key(event) {
    this.inputTarget.setCustomValidity("")
    if (event.key === "Enter") { event.preventDefault(); this.add() } // don't submit the whole form
    if (event.key === "Escape") { event.preventDefault(); this.close() }
  }

  // A typed choice: the list's own if it is in it, otherwise a new one
  add() {
    const value = this.inputTarget.value.replace(/[\[\]]/g, "").trim().replace(/\s+/g, " ")
    if (!value) return
    // "🍔 Fast food" matches "fast food": the emoji in front doesn't count
    const same = (el) => el.textContent.trim().replace(/^[^\p{L}\p{N}]+/u, "").toLowerCase() === value.toLowerCase()
    const scope = this.element.closest("[data-chip-picker-scope]") || this.element

    const option = [...scope.querySelectorAll(".chip-pick")].find(same)
    if (option) { option.click(); return this.clear() }

    const existing = [...scope.querySelectorAll(".chip-option")].find(same)
    if (existing) {
      existing.animate([{ transform: "scale(1.12)" }, { transform: "scale(1)" }], 250)
      return this.clear()
    }
    if (scope.querySelectorAll("[data-custom]").length >= this.maxValue) {
      this.inputTarget.setCustomValidity(`${this.maxValue} extras maximum`)
      this.inputTarget.reportValidity()
      return
    }
    this.insert(value, "✨", value).dataset.custom = ""
    this.clear()
  }

  // Adds a selected chip before the "+" button
  insert(key, emoji, name) {
    const html = this.templateTarget.innerHTML
      .replaceAll("__KEY__", escape(key)).replaceAll("__EMOJI__", escape(emoji)).replaceAll("__NAME__", escape(name))
      .replaceAll("__ID__", `chip_${Date.now()}_${Math.random().toString(36).slice(2, 7)}`)
    const chip = document.createRange().createContextualFragment(html).firstElementChild
    this.buttonTarget.before(chip)
    return chip
  }

  clear() {
    this.inputTarget.value = ""
    this.inputTarget.focus()
  }
}

const escape = (text) =>
  text.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c])
