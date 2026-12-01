import { Controller } from "@hotwired/stimulus"

// Food chip: none → "like" → "avoid" → none
export default class extends Controller {
  static targets = ["input", "chip"]
  static states = ["", "like", "avoid"]
  static titles = { "": "No opinion", like: "I like", avoid: "I avoid" }

  connect() { this.render() }

  cycle() {
    const states = this.constructor.states
    this.inputTarget.value = states[(states.indexOf(this.inputTarget.value) + 1) % states.length]
    this.render()
  }

  render() {
    const value = this.inputTarget.value
    this.chipTarget.classList.toggle("chip-sun", value === "like")
    this.chipTarget.classList.toggle("chip-avoid", value === "avoid")
    this.chipTarget.title = this.constructor.titles[value]
    this.chipTarget.setAttribute("aria-label", `${this.chipTarget.textContent.trim()}: ${this.chipTarget.title}`)
  }
}
