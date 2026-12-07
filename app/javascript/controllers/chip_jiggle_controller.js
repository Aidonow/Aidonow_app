import { Controller } from "@hotwired/stimulus"

// Long press on a choice: the removable chips ([data-removable]) wiggle with a red cross.
// The cross removes the chip (a food from the list goes back to the "+" panel: "chip-jiggle:removed").
// A tap elsewhere or Escape stops. Nothing is saved before Save.
const HOLD_MS = 500
const MOVE_PX = 10

export default class extends Controller {
  connect() {
    this.onPointerDown = this.pointerDown.bind(this)
    this.onCancel = this.cancel.bind(this)
    this.onMove = this.move.bind(this)
    this.onClickCapture = this.clickCapture.bind(this)
    this.onOutside = this.outside.bind(this)
    this.onKey = this.key.bind(this)

    this.element.addEventListener("pointerdown", this.onPointerDown)
    this.element.addEventListener("pointermove", this.onMove)
    ;["pointerup", "pointercancel", "pointerleave"].forEach((e) => this.element.addEventListener(e, this.onCancel))
    this.element.addEventListener("click", this.onClickCapture, true) // before the chip's own click
    this.element.addEventListener("contextmenu", this.preventWhileHolding = (e) => { if (this.timer || this.editing) e.preventDefault() })
  }

  disconnect() {
    this.stop()
    this.element.removeEventListener("pointerdown", this.onPointerDown)
    this.element.removeEventListener("pointermove", this.onMove)
    ;["pointerup", "pointercancel", "pointerleave"].forEach((e) => this.element.removeEventListener(e, this.onCancel))
    this.element.removeEventListener("click", this.onClickCapture, true)
    this.element.removeEventListener("contextmenu", this.preventWhileHolding)
  }

  pointerDown(event) {
    if (this.editing || !event.target.closest(".chip-option") || event.button > 0) return
    this.start = { x: event.clientX, y: event.clientY }
    this.timer = setTimeout(() => {
      this.timer = null
      this.held = true // the click that ends this press must not toggle the chip
      this.begin()
    }, HOLD_MS)
  }

  move(event) {
    if (!this.timer) return
    if (Math.hypot(event.clientX - this.start.x, event.clientY - this.start.y) > MOVE_PX) this.cancel()
  }

  cancel() {
    clearTimeout(this.timer)
    this.timer = null
  }

  // While wiggling, a tap only stops the wiggle (the cross has its own action)
  clickCapture(event) {
    if (event.target.closest(".chip-x")) return
    if (this.held || this.editing) {
      event.preventDefault()
      event.stopPropagation()
      if (!this.held) this.stop()
      this.held = false
    }
  }

  begin() {
    const chips = this.element.querySelectorAll("[data-removable]")
    if (!chips.length) return
    this.editing = true
    this.element.classList.add("chip-editing")
    chips.forEach((chip) => this.addCross(chip))
    navigator.vibrate?.(15)
    setTimeout(() => {
      document.addEventListener("click", this.onOutside)
      document.addEventListener("keydown", this.onKey)
    })
  }

  stop() {
    this.editing = false
    this.element.classList.remove("chip-editing")
    this.element.querySelectorAll(".chip-x").forEach((x) => x.remove())
    document.removeEventListener("click", this.onOutside)
    document.removeEventListener("keydown", this.onKey)
  }

  addCross(chip) {
    if (chip.querySelector(".chip-x")) return
    const name = chip.querySelector(".chip-option")?.textContent.replace("✨", "").trim()
    const cross = document.createElement("button")
    cross.type = "button"
    cross.className = "chip-x"
    cross.textContent = "×"
    cross.setAttribute("aria-label", `Remove ${name}`)
    cross.addEventListener("click", (event) => { event.preventDefault(); this.remove(chip) })
    chip.append(cross)
  }

  remove(chip) {
    chip.querySelector(".chip-x")?.remove() // the chip may come back later
    this.dispatch("removed", { detail: { chip } })
    chip.remove()
    if (!this.element.querySelector("[data-removable]")) this.stop()
  }

  outside(event) {
    if (!this.element.contains(event.target)) this.stop()
  }

  key(event) {
    if (event.key === "Escape") this.stop()
  }
}
