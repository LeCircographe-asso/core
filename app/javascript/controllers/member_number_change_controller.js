import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["modal", "form", "membershipTypeSelect", "suggestedNumber", "customNumber", "error"]

  connect() {
    this.originalValue = this.customNumberTarget.value
  }

  // The modal is a <dialog class="modal">: Escape, focus and the backdrop are handled by the
  // browser and modal_dialogs.js; × and Annuler close it on their own (method="dialog").
  showChangeForm() {
    if (!this.modalTarget.open) this.modalTarget.showModal()
  }

  updateSuggestedNumber() {
    const membershipType = this.membershipTypeSelectTarget.value
    this.generateSuggestedNumber(membershipType)
  }

  generateNewNumber() {
    const membershipType = this.membershipTypeSelectTarget.value
    this.generateSuggestedNumber(membershipType)
  }

  generateSuggestedNumber(membershipType) {
    // Faire une requête AJAX pour générer un nouveau numéro
    fetch('/admin/member_numbers/suggest', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-CSRF-Token': document.querySelector('meta[name="csrf-token"]').content,
        'X-Requested-With': 'XMLHttpRequest'
      },
      body: JSON.stringify({
        membership_type: membershipType
      })
    })
    .then(response => response.json())
    .then(data => {
      if (data.success) {
        this.suggestedNumberTarget.value = data.suggested_number
        this.customNumberTarget.value = data.suggested_number
      } else {
        this.showError(data.error || 'Erreur lors de la génération du numéro')
      }
    })
    .catch(error => {
      console.error('Error:', error)
      this.showError('Erreur de connexion')
    })
  }

  // Runs on the dialog's "close" event, whatever closed it.
  resetForm() {
    this.formTarget.reset()
    this.customNumberTarget.value = this.originalValue
    this.errorTarget.textContent = ""
    this.errorTarget.classList.add("hidden")
  }

  submitChange(event) {
    // "Annuler" (formmethod="dialog") only closes the modal: let the browser do it.
    if (event.submitter?.getAttribute("formmethod") === "dialog") return

    event.preventDefault()

    const formData = new FormData(this.formTarget)

    fetch(this.formTarget.action, {
      method: "PATCH",
      headers: {
        "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]').content,
        "X-Requested-With": "XMLHttpRequest"
      },
      body: formData
    })
      .then(response => response.json())
      .then(data => {
        if (data.success) {
          window.location.reload()
        } else {
          this.showError(data.error || "Erreur lors du changement de numéro")
        }
      })
      .catch(() => this.showError("Erreur de connexion"))
  }

  // Shown inside the modal: while it is open, the rest of the page sits under its backdrop.
  showError(message) {
    this.errorTarget.textContent = message
    this.errorTarget.classList.remove("hidden")
  }
}
