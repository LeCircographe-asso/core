import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// Ligne de tableau entièrement cliquable (liste des adhérents) : un clic n'importe où ouvre la
// fiche. Gardé en JS plutôt qu'un lien étiré en CSS, pour que l'email ou le téléphone de la
// ligne restent sélectionnables à la souris.
export default class extends Controller {
  static values = { url: String }

  visit(event) {
    if (event.target.closest("a, button, input, select, textarea")) return
    // Le clic qui termine une sélection de texte (pour copier un email…) n'ouvre pas la fiche.
    if (window.getSelection()?.toString()) return

    if (event.metaKey || event.ctrlKey || event.shiftKey || event.button === 1) {
      window.open(this.urlValue, "_blank")
      return
    }
    Turbo.visit(this.urlValue)
  }
}
