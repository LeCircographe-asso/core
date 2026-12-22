import { Controller } from "@hotwired/stimulus"

// Connects to data-controller="nested-rows"
// Ajoute et retire des lignes d'un formulaire imbriqué (accepts_nested_attributes_for).
export default class extends Controller {
  static targets = ["template", "rows", "row"]

  add() {
    // Index unique, jamais celui d'une ligne déjà rendue par le serveur.
    this.rowsTarget.insertAdjacentHTML("beforeend", this.templateTarget.innerHTML.replaceAll("__INDEX__", Date.now()))
    this.rowTargets.at(-1).querySelector("input:not([type=hidden])")?.focus()
  }

  remove(event) {
    const row = event.currentTarget.closest("[data-nested-rows-target='row']")
    // Masquée plutôt que supprimée : le serveur doit recevoir _destroy pour une ligne enregistrée.
    row.querySelector("[data-nested-rows-target='destroy']").value = "1"
    row.hidden = true
    row.style.display = "none"
  }
}
