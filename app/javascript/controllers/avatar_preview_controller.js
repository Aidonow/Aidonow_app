import { Controller } from "@hotwired/stimulus"

// Picture picker: the big avatar at the top follows the choice before saving
export default class extends Controller {
  static targets = ["current"]

  // Copies the chosen picture (or the initial) into the preview, at the preview's size
  pick(event) {
    const chosen = event.target.nextElementSibling
    if (!chosen) return
    const copy = chosen.cloneNode(true)
    copy.removeAttribute("loading")
    copy.classList.add("avatar-initial", "avatar-xl")
    if (copy.tagName === "IMG") copy.classList.add("avatar-img")
    this.currentTarget.replaceChildren(copy)
  }
}
