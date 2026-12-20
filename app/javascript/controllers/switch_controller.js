import { Controller } from "@hotwired/stimulus"

// Interrupteur (shared/_switch). Turbo désactive le bouton pendant l'envoi, ce qui lui retire le focus :
// on le lui rend, pour qu'au clavier on ne reparte pas du haut de la page après chaque réglage.
export default class extends Controller {
  refocus (event) {
    if (document.activeElement !== document.body) return
    event.detail.formSubmission.submitter?.focus({ preventScroll: true })
  }
}
