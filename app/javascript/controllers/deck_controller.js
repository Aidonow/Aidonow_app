import { Controller } from "@hotwired/stimulus"

// The voting deck (suggestions/_deck): one card on top, the next one peeking behind.
// - Tap a star: the card flies away (left for 1-2 ★, up for 3 ★, right for 4-5 ★)
//   and the vote is sent in the background (VotesController answers 204).
// - Drag the card sideways and let go past the threshold: skipped, it goes to the back of the deck.
// - Undo: the last card that left comes back on top.
// When no card is left, the end card shows (submit the votes, or back to the recap).
export default class extends Controller {
  static targets = ["stack", "card", "controls", "undo", "end", "count", "bar"]
  static values = { rated: Number, total: Number }

  static THRESHOLD = 90 // px of drag to skip a card

  connect() {
    this.queue = [...this.cardTargets]
    this.history = [] // cards that left, most recent last
    this.stackTarget.classList.add("is-ready") // without JS, only the first card shows
    this.layout()
  }

  // ---- Rating -------------------------------------------------------------------

  rate(event) {
    event.preventDefault()
    const form = event.target
    const card = form.closest(".deck-card")
    if (card !== this.queue[0]) return

    const stars = Number(event.submitter?.dataset.stars ?? form.querySelector("[data-stars]").dataset.stars)
    const wasRated = card.querySelector(".star-btn.filled") !== null
    this.fillStars(card, stars)
    if (!wasRated) this.ratedValue += 1
    this.leave(card, stars <= 2 ? "left" : stars === 3 ? "up" : "right")

    fetch(form.action, {
      method: "POST",
      body: new FormData(form),
      headers: { Accept: "application/json" },
      credentials: "same-origin",
      redirect: "manual"
    }).then((response) => {
      if (response.status !== 204) this.fail()
    }).catch(() => this.fail())
  }

  // The vote was refused (vote closed, votes submitted elsewhere) or the network failed:
  // reload, the server knows best. A full reload, as the deck is turbo-permanent.
  fail() {
    window.location.reload()
  }

  fillStars(card, stars) {
    card.querySelectorAll(".star-btn").forEach((button) => {
      const value = Number(button.dataset.stars)
      button.classList.toggle("filled", value <= stars)
      button.setAttribute("aria-pressed", value === stars)
    })
  }

  // ---- Skip & undo --------------------------------------------------------------

  skip() {
    const card = this.queue[0]
    if (card) this.leave(card, "left", { skip: true })
  }

  undo() {
    const card = this.history.pop()
    if (!card) return

    const index = this.queue.indexOf(card) // a skipped card is also at the back of the queue
    if (index !== -1) this.queue.splice(index, 1)
    this.queue.unshift(card)
    card.classList.remove("fly-left", "fly-right", "fly-up")
    card.style.transform = ""
    this.layout()
  }

  // Sends the top card away; a skipped card goes to the back of the deck
  leave(card, direction, { skip = false } = {}) {
    this.queue.shift()
    if (skip) this.queue.push(card)
    this.history.push(card)

    card.classList.add(`fly-${direction}`) // flies from where the drag left it
    card.addEventListener("animationend", () => {
      card.classList.remove(`fly-${direction}`)
      card.style.transform = ""
      this.layout()
    }, { once: true })
    this.layout()
  }

  // ---- Dragging -----------------------------------------------------------------

  dragStart(event) {
    const card = event.currentTarget
    if (card !== this.queue[0] || event.button > 0) return
    if (event.target.closest("button, a, summary, form")) return // let stars, links… work

    this.drag = { card, x: event.clientX, y: event.clientY, dx: 0, pointerId: event.pointerId }
    card.setPointerCapture(event.pointerId)
    card.classList.add("is-dragging")
    this.onMove = (e) => this.dragMove(e)
    this.onEnd = (e) => this.dragEnd(e)
    card.addEventListener("pointermove", this.onMove)
    card.addEventListener("pointerup", this.onEnd)
    card.addEventListener("pointercancel", this.onEnd)
  }

  dragMove(event) {
    const { card, x, y } = this.drag
    const dx = event.clientX - x
    const dy = event.clientY - y
    this.drag.dx = dx
    card.style.transform = `translate(${dx}px, ${dy * 0.15}px) rotate(${dx / 18}deg)`
    card.classList.toggle("show-skip", Math.abs(dx) > this.constructor.THRESHOLD)
  }

  dragEnd(event) {
    const { card, dx, pointerId } = this.drag
    this.drag = null
    card.removeEventListener("pointermove", this.onMove)
    card.removeEventListener("pointerup", this.onEnd)
    card.removeEventListener("pointercancel", this.onEnd)
    if (card.hasPointerCapture(pointerId)) card.releasePointerCapture(pointerId)
    card.classList.remove("is-dragging", "show-skip")

    if (event.type === "pointerup" && Math.abs(dx) > this.constructor.THRESHOLD) {
      this.leave(card, dx < 0 ? "left" : "right", { skip: true })
    } else {
      card.style.transform = "" // springs back (CSS transition)
    }
  }

  // ---- Display ------------------------------------------------------------------

  layout() {
    this.cardTargets.forEach((card) => card.classList.remove("is-top", "is-next"))
    const [top, next] = this.queue.filter((card) => !this.isFlying(card))
    if (top) top.classList.add("is-top")
    if (next) next.classList.add("is-next")

    const done = this.queue.length === 0
    this.endTarget.hidden = !done
    this.stackTarget.hidden = done && !this.cardTargets.some((card) => this.isFlying(card))
    this.controlsTarget.classList.toggle("is-done", done)
    this.undoTarget.disabled = this.history.length === 0
  }

  isFlying(card) {
    return /\bfly-/.test(card.className)
  }

  ratedValueChanged() {
    const rated = Math.min(this.ratedValue, this.totalValue)
    if (this.hasCountTarget) this.countTarget.textContent = rated
    if (this.hasBarTarget) this.barTarget.style.width = `${Math.round(100 * rated / this.totalValue)}%`
  }
}
