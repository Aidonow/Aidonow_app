import { Controller } from "@hotwired/stimulus"

// An app-style pop-up (shared/_flashes, notifications/_notification).
// Slides in, shows the time left with a thin bar, hides by itself; ✕, a tap or a swipe up hides it now.
// A notification tells the server it was shown (readUrl), so it doesn't come back at the next visit.
export default class extends Controller {
  static values = { delay: { type: Number, default: 4000 }, readUrl: String }

  connect() {
    this.element.style.setProperty("--toast-delay", `${this.delayValue}ms`)
    this.timer = setTimeout(() => this.hide(), this.delayValue)
    if (this.hasReadUrlValue) this.markRead()

    // Swipe up to dismiss
    this.element.addEventListener("touchstart", this.touchStart, { passive: true })
    this.element.addEventListener("touchmove", this.touchMove, { passive: true })
    this.element.addEventListener("touchend", this.touchEnd)
  }

  disconnect() {
    clearTimeout(this.timer)
  }

  hide() {
    clearTimeout(this.timer)
    this.element.classList.add("app-toast-leaving")
    setTimeout(() => this.element.remove(), 250)
  }

  markRead() {
    const token = document.querySelector("meta[name=csrf-token]")?.content
    fetch(this.readUrlValue, { method: "PATCH", headers: { "X-CSRF-Token": token } }).catch(() => {})
  }

  touchStart = (event) => {
    this.startY = event.touches[0].clientY
  }

  touchMove = (event) => {
    const dy = Math.min(0, event.touches[0].clientY - this.startY)
    this.element.style.transform = `translateY(${dy}px)`
  }

  touchEnd = (event) => {
    const dy = event.changedTouches[0].clientY - this.startY
    this.element.style.transform = ""
    if (dy < -30) {
      event.preventDefault() // a swipe is not a tap on the link
      this.hide()
    }
  }
}
