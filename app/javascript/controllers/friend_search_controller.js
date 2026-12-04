import { Controller } from "@hotwired/stimulus"

// Name autocomplete for "Invite a friend": suggests people you've traveled with,
// picking one fills the hidden user_id and submits.
export default class extends Controller {
  static targets = ["input", "userId", "list"]
  static values = { url: String }

  // Live refresh (morph): keep the form as it is while it is still on the page, so what you're
  // typing stays. When the refreshed page no longer has it (vote launched), let Turbo remove it.
  keepWhileTyping(event) {
    if (event.target === this.element && event.detail.newElement) event.preventDefault()
  }

  search() {
    this.userIdTarget.value = "" // typed text again: forget a previous pick
    clearTimeout(this.timer)
    const q = this.inputTarget.value.trim()
    if (q.length < 1 || q.includes("@")) return this.close()
    this.timer = setTimeout(() => this.fetch(q), 150)
  }

  async fetch(q) {
    const response = await fetch(`${this.urlValue}?q=${encodeURIComponent(q)}`, { headers: { Accept: "application/json" } })
    if (!response.ok) return this.close()
    this.render(await response.json())
  }

  render(users) {
    this.active = -1
    if (users.length === 0) {
      this.listTarget.innerHTML = `<li class="friend-empty">Not among people you've traveled with. Try their email or share the invite link.</li>`
    } else {
      this.listTarget.innerHTML = ""
      users.forEach((user) => {
        const li = document.createElement("li")
        li.setAttribute("role", "option")
        li.dataset.id = user.id
        li.dataset.name = user.name
        li.innerHTML = `<span class="avatar-initial avatar-md ${user.color}"></span><span></span>`
        li.firstChild.textContent = user.initial
        li.lastChild.textContent = user.name
        li.addEventListener("mousedown", (e) => { e.preventDefault(); this.pick(li) })
        this.listTarget.appendChild(li)
      })
    }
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
    this.inputTarget.value = li.dataset.name
    this.userIdTarget.value = li.dataset.id
    this.close()
    this.element.requestSubmit()
  }

  close() {
    this.listTarget.hidden = true
    this.inputTarget.setAttribute("aria-expanded", "false")
  }
}
