import { Controller } from "@hotwired/stimulus"
import { loadGoogleMaps } from "lib/google_maps"
import { stopStates, nowFrom } from "lib/plan_clock"

// The map of a day on "Plan decided!" (map view): its places as emoji markers, joined in the order of the day,
// along the real way Google computed when the plan was decided (on foot, by public transport or by car;
// a straight line when there is none), coloured like the timeline from the phone's clock (lib/plan_clock):
//   done → green, current place → coral and pulsing, the way to the next place → coral dashes moving towards it,
//   upcoming → Google's route blue, a little transparent.
// Places Google couldn't locate stay in the legend only. Recomputed every minute.
const COLORS = { done: "#14936D", active: "#FF6E5A", upcoming: "#4285F4" }

export default class extends Controller {
  static targets = ["canvas", "legendItem"]
  static values = {
    stops: Array,  // [{ number, name, emoji, lat, lng, start, end, mode, path }] in the order of the day;
                   // mode and path (encoded polyline): the way to the next place
    apiKey: String,
    mapId: String,
    now: String    // development only: ?now=2026-12-12T13:30 to simulate a time
  }

  connect() {
    this.update = this.update.bind(this)
    if (!this.element.hidden) this.show()
  }

  disconnect() {
    clearInterval(this.timer)
    clearInterval(this.flowTimer)
  }

  // Called on "plan-view:shown": only builds the map the first time the map view is shown
  shown(event) {
    if (event?.detail?.mode === "map") this.show()
  }

  async show() {
    if (this.started) return
    this.started = true
    this.updateLegend()
    this.timer = setInterval(this.update, 60_000)

    const located = this.stopsValue.map((stop, index) => ({ ...stop, index })).filter((s) => s.lat != null && s.lng != null)
    if (located.length === 0) return this.message("No place of this day is on the map.")

    let libraries
    try {
      await loadGoogleMaps(this.apiKeyValue)
      libraries = await Promise.all(["maps", "marker", "core", "geometry"].map((name) => google.maps.importLibrary(name)))
    } catch {
      return this.message("The map couldn't load.")
    }
    const [{ Map, Polyline }, { AdvancedMarkerElement }, { LatLngBounds }, { encoding }] = libraries

    this.map = new Map(this.canvasTarget, {
      mapId: this.mapIdValue, disableDefaultUI: true, zoomControl: true,
      gestureHandling: "cooperative", clickableIcons: false
    })
    const position = (s) => ({ lat: s.lat, lng: s.lng })

    // From each place to the next one, under the markers: Google's way when it was computed for these two
    this.legs = located.slice(1).map((to, i) => {
      const from = located[i]
      const next = to.index === from.index + 1
      const path = next && from.path ? encoding.decodePath(from.path) : [position(from), position(to)]
      return { from: from.index, to: to.index, mode: next ? from.mode : "walk", path,
               line: new Polyline({ map: this.map, path, zIndex: 1 }) }
    })

    // Every place and way of the day in view
    if (located.length === 1) {
      this.map.setCenter(position(located[0]))
      this.map.setZoom(15)
    } else {
      const bounds = new LatLngBounds()
      located.forEach((s) => bounds.extend(position(s)))
      this.legs.forEach((leg) => leg.path.forEach((point) => bounds.extend(point)))
      this.map.fitBounds(bounds, 48)
    }

    this.markers = located.map((stop) => {
      const content = document.createElement("div")
      content.className = "plan-map-marker"
      const emoji = document.createElement("span")
      emoji.textContent = stop.emoji
      const number = document.createElement("span")
      number.className = "plan-map-marker-number"
      number.textContent = stop.number
      content.append(emoji, number)
      new AdvancedMarkerElement({ map: this.map, position: position(stop), content, title: stop.name, zIndex: 2 })
      return { index: stop.index, content }
    })

    this.update()
  }

  update() {
    const { reached, states } = this.states()
    this.updateLegend(states)
    if (!this.markers) return

    this.markers.forEach(({ index, content }) => {
      for (const state of ["done", "current", "upcoming"]) content.classList.toggle(`is-${state}`, states[index] === state)
    })

    // The way between two places: done once the next one is reached, active from the first one until then
    let active = null
    this.legs.forEach((leg) => {
      const state = reached >= leg.to ? "done" : (reached >= leg.from ? "active" : "upcoming")
      leg.line.setOptions(lineStyle(state, leg.mode))
      if (state === "active") active = leg.line
    })
    this.flow(active)
  }

  // The coral dashes move towards the next place, like the coral flowing down the timeline
  flow(line) {
    clearInterval(this.flowTimer)
    if (!line || window.matchMedia("(prefers-reduced-motion: reduce)").matches) return

    let offset = 0
    this.flowTimer = setInterval(() => {
      offset = (offset + 1) % 16
      const icons = line.get("icons")
      icons[0].offset = `${offset}px`
      line.set("icons", icons)
    }, 60)
  }

  updateLegend(states = this.states().states) {
    this.legendItemTargets.forEach((item, i) => {
      for (const state of ["done", "current", "upcoming"]) item.classList.toggle(`is-${state}`, states[i] === state)
    })
  }

  states() {
    return stopStates(this.stopsValue, nowFrom(this.nowValue))
  }

  message(text) {
    this.canvasTarget.classList.add("is-empty")
    this.canvasTarget.textContent = text
  }
}

// By public transport or by car, the way is thicker than on foot
function lineStyle(state, mode) {
  const ride = mode === "transit" || mode === "drive"
  const weight = ride ? 6 : 4
  if (state === "done") return { strokeColor: COLORS.done, strokeOpacity: 1, strokeWeight: weight, icons: [] }
  if (state === "upcoming") return { strokeColor: COLORS.upcoming, strokeOpacity: 0.7, strokeWeight: weight, icons: [] }

  // The dashes are drawn as symbols repeated along an invisible line, so that they can move
  const symbol = { path: "M 0,-1 0,1", strokeColor: COLORS.active, strokeOpacity: 1, scale: ride ? 6 : 4 }
  return { strokeOpacity: 0, strokeWeight: weight, icons: [{ icon: symbol, offset: "0", repeat: "16px" }] }
}
