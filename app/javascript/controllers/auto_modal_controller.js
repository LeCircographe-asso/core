import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// For a <dialog class="modal"> that the server sends already meant to be open: the admin forms
// (FAQ, partners, board) loaded into the "modal" turbo-frame by their Add / Edit links.
//
// - Opens as soon as it lands on the page.
// - Once closed (×, Annuler, Escape, backdrop), empties its frame and forgets the frame's src,
//   so opening the same form again reloads it. When the form came as a whole page instead
//   (a validation error re-renders it with turbo_frame "_top"), closing goes back to the list.
export default class extends Controller {
  static values = { closeUrl: String }

  connect() {
    this.leaving = false
    if (!this.element.open) this.element.showModal()
  }

  // turbo:before-cache@document: the page is being left (e.g. after a successful save),
  // modal_dialogs.js closes the dialog for the cache, there is nothing to clean up or visit.
  leave() {
    this.leaving = true
  }

  closed() {
    if (this.leaving || !this.element.isConnected) return

    const frame = this.element.closest("turbo-frame")

    if (frame?.hasAttribute("src")) {
      frame.removeAttribute("src")
      frame.replaceChildren()
    } else if (this.hasCloseUrlValue) {
      Turbo.visit(this.closeUrlValue)
    }
  }
}
