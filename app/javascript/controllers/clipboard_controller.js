import { Controller } from "@hotwired/stimulus"

// Copies the invite link and shows "Copied!" for a moment
export default class extends Controller {
  static targets = ["source", "button"]

  select() { this.sourceTarget.select() }

  async copy() {
    const label = this.buttonTarget.textContent
    try {
      await navigator.clipboard.writeText(this.sourceTarget.value)
    } catch {
      this.sourceTarget.select()
      document.execCommand("copy") // fallback for http / older browsers
    }
    this.buttonTarget.textContent = "Copied!"
    setTimeout(() => (this.buttonTarget.textContent = label), 1500)
  }
}
