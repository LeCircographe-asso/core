import { Controller } from "@hotwired/stimulus"

// Shows or hides the password of the field next to the button (shared/_password_toggle).
export default class extends Controller {
  toggle(event) {
    const button = event.currentTarget
    const field = this.element.querySelector("input")
    const show = field.type === "password"

    field.type = show ? "text" : "password"
    button.setAttribute("aria-pressed", show)
    button.querySelector("i").classList.toggle("fa-eye", !show)
    button.querySelector("i").classList.toggle("fa-eye-slash", show)
  }
}
