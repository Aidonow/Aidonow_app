import { Controller } from "@hotwired/stimulus"

// Types a sentence, pauses, erases it, types the next one.
// The last sentence ("Finishing…") stays until the page refreshes.
export default class extends Controller {
  static targets = ["output"]
  static values = {
    phrases: Array,
    typeSpeed: { type: Number, default: 40 },  // ms per letter
    eraseSpeed: { type: Number, default: 15 },
    pause: { type: Number, default: 1200 }     // ms the sentence stays on screen
  }

  connect() {
    this.stopped = false
    this.reduceMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches
    this.run()
  }

  disconnect() { this.stopped = true }

  async run() {
    const phrases = this.phrasesValue
    for (let i = 0; i < phrases.length; i++) {
      const last = i === phrases.length - 1
      if (this.reduceMotion) {
        this.outputTarget.textContent = phrases[i]
        if (!last && !(await this.wait(2000))) return
        continue
      }
      if (!(await this.type(phrases[i]))) return
      if (last) break
      if (!(await this.wait(this.pauseValue))) return
      if (!(await this.erase())) return
    }
  }

  async type(text) {
    for (let n = 1; n <= text.length; n++) {
      this.outputTarget.textContent = text.slice(0, n)
      if (!(await this.wait(this.typeSpeedValue))) return false
    }
    return true
  }

  async erase() {
    const text = this.outputTarget.textContent
    for (let n = text.length - 1; n >= 0; n--) {
      this.outputTarget.textContent = text.slice(0, n)
      if (!(await this.wait(this.eraseSpeedValue))) return false
    }
    return true
  }

  // Resolves false once the controller is gone, so the loop stops
  wait(ms) {
    return new Promise((resolve) => setTimeout(() => resolve(!this.stopped), ms))
  }
}
