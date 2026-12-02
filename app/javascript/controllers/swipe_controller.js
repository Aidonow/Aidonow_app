import { Controller } from "@hotwired/stimulus"

// Flash cards: swipe left for the next card, right for the previous one (no rating)
export default class extends Controller {
  static targets = ["previous", "next"]

  start(event) {
    const touch = event.changedTouches[0]
    this.startX = touch.clientX
    this.startY = touch.clientY
  }

  end(event) {
    if (this.startX == null) return
    const touch = event.changedTouches[0]
    const dx = touch.clientX - this.startX
    const dy = touch.clientY - this.startY
    this.startX = null

    // Ignore taps and vertical scrolling
    if (Math.abs(dx) < 60 || Math.abs(dx) < Math.abs(dy) * 1.5) return

    if (dx < 0 && this.hasNextTarget) this.nextTarget.click()
    if (dx > 0 && this.hasPreviousTarget) this.previousTarget.click()
  }
}
