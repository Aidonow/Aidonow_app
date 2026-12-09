import { Controller } from "@hotwired/stimulus"
import { stopStates, nowFrom } from "lib/plan_clock"

// The path of a day on "Plan decided!", like a delivery tracker: it follows the phone's clock.
// Each stop (arrival, places, departure) has data-start and maybe data-end, as local wall times
// ("2026-12-12T09:00"): once there, the phone is on the destination's time, so no time zone maths.
//   done      → icon and line in green
//   current   → we are at this place: icon ringed in coral
//   the line from the place reached to the next stop: coral flows down it, again and again,
//   while at the place and on the way, until the next stop is reached
// Nothing is saved: it is only a view, recomputed every minute.
// On opening, the page scrolls to where the group is (see scrollToFocus).
// Where the group is comes from lib/plan_clock, shared with the map view.
export default class extends Controller {
  static targets = ["stop", "travelLine"]
  static values = { now: String } // development only: ?now=2026-12-12T13:30 to simulate a time

  connect() {
    this.update = this.update.bind(this)
    this.update()
    this.scrollToFocus()
    this.timer = setInterval(this.update, 60_000)
    window.addEventListener("resize", this.update)
  }

  disconnect() {
    clearInterval(this.timer)
    window.removeEventListener("resize", this.update)
  }

  update() {
    const stops = this.stopTargets
    if (stops.length === 0) return

    const { reached, states } = stopStates(
      stops.map((stop) => ({ start: stop.dataset.start, end: stop.dataset.end })), nowFrom(this.nowValue)
    )

    stops.forEach((stop, i) => {
      for (const state of ["done", "current", "upcoming"]) stop.classList.toggle(`is-${state}`, states[i] === state)
      if (states[i] === "current") stop.setAttribute("aria-current", "step")
      else stop.removeAttribute("aria-current")
    })

    // The stop to show on opening: the place the group is at, else the one it is heading to
    const current = stops.find((stop) => stop.classList.contains("is-current"))
    this.focusStop = current || (reached >= 0 && reached < stops.length - 1 ? stops[reached + 1] : null)

    this.drawLine(reached)
  }

  // Once, on opening: puts that stop in the middle of the screen. Only today has one, so a single day scrolls.
  // Not if the reader already scrolled (or the page came back scrolled, e.g. after a Turbo refresh).
  scrollToFocus() {
    if (!this.focusStop || window.scrollY > 0) return

    const smooth = !window.matchMedia("(prefers-reduced-motion: reduce)").matches
    requestAnimationFrame(() => {
      this.focusStop.scrollIntoView({ block: "center", behavior: smooth ? "smooth" : "auto" })
    })
  }

  // The green line, from the first icon to the last place reached.
  // Then the coral line towards the next stop grows downwards, again and again (CSS).
  drawLine(reached) {
    const style = this.element.style
    const traveling = reached >= 0 && reached < this.stopTargets.length - 1
    this.element.classList.toggle("is-traveling", traveling)
    if (reached < 0) {
      style.setProperty("--progress-height", "0px")
      return
    }

    const centers = this.stopTargets.map((stop) => this.iconCenter(stop))
    const from = centers[reached]
    style.setProperty("--progress-top", `${centers[0]}px`)
    style.setProperty("--progress-height", `${from - centers[0]}px`)

    if (traveling && this.hasTravelLineTarget) {
      this.travelLineTarget.style.top = `${from}px`
      this.travelLineTarget.style.height = `${centers[reached + 1] - from}px`
    }
  }

  iconCenter(stop) {
    const icon = stop.querySelector(".plan-icon") || stop
    const box = icon.getBoundingClientRect()
    return box.top + box.height / 2 - this.element.getBoundingClientRect().top
  }
}

