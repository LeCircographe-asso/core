import { Controller } from "@hotwired/stimulus"

// Connects to data-controller="category-fields"
// Affiche un <fieldset> selon la valeur d'un <select>. Désactivé quand il est masqué :
// ses champs ne sont alors ni obligatoires ni envoyés.
export default class extends Controller {
  static targets = ["select", "fields"]
  static values = { show: String }

  connect() {
    this.refresh()
  }

  refresh() {
    const visible = this.selectTarget.value === this.showValue
    this.fieldsTarget.hidden = !visible
    this.fieldsTarget.disabled = !visible
  }
}
