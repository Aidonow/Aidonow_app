import { Controller } from "@hotwired/stimulus"

// "Plan decided!": one button at the bottom switches every day between the route view (the timeline)
// and the map view (a map card per day). The last choice is kept on the phone.
// Maps only load the first time the map view is shown (plan_map_controller listens to "plan-view:shown").
const STORAGE_KEY = "aidonow:plan-view"

export default class extends Controller {
  static targets = ["route", "map", "label", "icon"]
  static values = { mode: { type: String, default: "route" } }

  connect() {
    this.modeValue = this.saved() === "map" ? "map" : "route"
  }

  toggle() {
    this.modeValue = this.modeValue === "map" ? "route" : "map"
    try { localStorage.setItem(STORAGE_KEY, this.modeValue) } catch { /* private browsing: not kept */ }
  }

  modeValueChanged() {
    const map = this.modeValue === "map"
    this.routeTargets.forEach((el) => { el.hidden = map })
    this.mapTargets.forEach((el) => { el.hidden = !map })
    if (this.hasLabelTarget) this.labelTarget.textContent = map ? "Route view" : "Map view"
    if (this.hasIconTarget) this.iconTarget.className = `fa-solid ${map ? "fa-route" : "fa-map-location-dot"}`
    // The maps start, or the timelines redraw their line now that they have a size again
    this.dispatch("shown", { target: window, detail: { mode: this.modeValue } })
  }

  saved() {
    try { return localStorage.getItem(STORAGE_KEY) } catch { return null }
  }
}
