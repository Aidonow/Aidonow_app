import { Controller } from "@hotwired/stimulus"

// Live place autocomplete for the trip destination.
// Queries Photon (OpenStreetMap geocoder, free, no API key) as you type.
const ENDPOINT = "https://photon.komoot.io/api/"
const LAYERS = ["city", "district", "county", "state", "country"]

export default class extends Controller {
  static targets = ["input", "list"]

  search() {
    clearTimeout(this.timer)
    const q = this.inputTarget.value.trim()
    if (q.length < 2) return this.close()
    this.timer = setTimeout(() => this.fetch(q), 250)
  }

  async fetch(q) {
    this.controller?.abort() // drop a slower, outdated request
    this.controller = new AbortController()
    const params = new URLSearchParams({ q, limit: 6, lang: "en" })
    LAYERS.forEach((layer) => params.append("layer", layer))
    try {
      const response = await fetch(`${ENDPOINT}?${params}`, { signal: this.controller.signal })
      if (!response.ok) return this.close()
      const data = await response.json()
      if (this.inputTarget.value.trim() !== q) return // user kept typing
      this.render(this.places(data.features || []))
    } catch (e) {
      if (e.name !== "AbortError") this.close()
    }
  }

  // "London" + "England, United Kingdom", without duplicates.
  places(features) {
    const seen = new Set()
    return features.map(({ properties: p }) => {
      const context = [...new Set([p.state, p.country])].filter((part) => part && part !== p.name)
      const value = p.country && p.country !== p.name ? `${p.name}, ${p.country}` : p.name
      return { name: p.name, context: context.join(", "), value }
    }).filter((place) => {
      const key = `${place.name}|${place.context}`
      if (!place.name || seen.has(key)) return false
      seen.add(key)
      return true
    })
  }

  render(places) {
    this.active = -1
    this.listTarget.innerHTML = ""
    if (places.length === 0) {
      this.listTarget.innerHTML = `<li class="friend-empty">No place found</li>`
    }
    places.forEach((place) => {
      const li = document.createElement("li")
      li.setAttribute("role", "option")
      li.dataset.value = place.value
      li.innerHTML = `<i class="fa-solid fa-location-dot"></i><span></span><span class="place-context"></span>`
      li.children[1].textContent = place.name
      li.children[2].textContent = place.context
      li.addEventListener("mousedown", (e) => { e.preventDefault(); this.pick(li) })
      this.listTarget.appendChild(li)
    })
    this.listTarget.hidden = false
    this.inputTarget.setAttribute("aria-expanded", "true")
  }

  navigate(event) {
    const items = [...this.listTarget.querySelectorAll("[role=option]")]
    if (this.listTarget.hidden || items.length === 0) return
    if (event.key === "ArrowDown" || event.key === "ArrowUp") {
      event.preventDefault()
      const step = event.key === "ArrowDown" ? 1 : -1
      this.active = (this.active + step + items.length) % items.length
      items.forEach((li, i) => li.setAttribute("aria-selected", i === this.active))
    } else if (event.key === "Enter" && this.active >= 0) {
      event.preventDefault()
      this.pick(items[this.active])
    } else if (event.key === "Escape") {
      this.close()
    }
  }

  pick(li) {
    this.inputTarget.value = li.dataset.value
    this.inputTarget.dispatchEvent(new Event("change", { bubbles: true }))
    this.close()
  }

  close() {
    clearTimeout(this.timer)
    this.listTarget.hidden = true
    this.inputTarget.setAttribute("aria-expanded", "false")
  }

  disconnect() {
    clearTimeout(this.timer)
    this.controller?.abort()
  }
}
