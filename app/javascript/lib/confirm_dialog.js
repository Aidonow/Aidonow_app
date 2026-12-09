// Replaces the browser's grey confirm() of data-turbo-confirm with an app-style window
// (the <dialog id="confirm-dialog"> in layouts/application).
// On the form: data-turbo-confirm="Delete this trip?", optional data-confirm-button="Delete"
// and data-confirm-danger (red button for what can't be undone).
import { Turbo } from "@hotwired/turbo-rails"

Turbo.config.forms.confirm = (message, form) => {
  const dialog = document.getElementById("confirm-dialog")
  if (!dialog?.showModal) return Promise.resolve(window.confirm(message))

  const ok = dialog.querySelector("[value=confirm]")
  dialog.querySelector(".confirm-dialog-text").textContent = message
  ok.textContent = form?.dataset.confirmButton || "Confirm"
  ok.classList.toggle("btn-danger-solid", form?.hasAttribute("data-confirm-danger") || false)
  dialog.returnValue = ""
  dialog.showModal()

  return new Promise((resolve) => {
    dialog.addEventListener("close", () => resolve(dialog.returnValue === "confirm"), { once: true })
  })
}

// A tap on the dark backdrop cancels
document.addEventListener("click", (event) => {
  if (event.target.id === "confirm-dialog") event.target.close("cancel")
})
