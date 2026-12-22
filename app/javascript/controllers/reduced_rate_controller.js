import { Controller } from "@hotwired/stimulus"

// Connects to data-controller="reduced-rate"
export default class extends Controller {
  static targets = ["details", "checkbox", "reason", "proof"]

  connect() {
    this.refresh()
  }

  refresh() {
    this.toggleDetails()
    this.toggleProof()
  }

  isReducedRateActive() {
    const checkbox = this.checkboxTarget || this.element.querySelector('input[type="checkbox"]')
    return checkbox ? checkbox.checked : false
  }

  toggleDetails() {
    if (!this.hasDetailsTarget) return

    if (this.isReducedRateActive()) {
      this.detailsTarget.classList.remove('hidden')
    } else {
      // Only hide if no value is present
      const select = this.detailsTarget.querySelector('select')
      if (!select || select.value === '') {
        this.detailsTarget.classList.add('hidden')
      }
    }
  }

  // Action when the checkbox changes
  checkboxChanged() {
    this.refresh()
  }

  reasonChanged() {
    this.toggleProof()
  }

  toggleProof() {
    if (!this.hasProofTarget || !this.hasReasonTarget) return

    const shouldShowProof = this.reasonTarget.value === "Autre"
    this.proofTarget.classList.toggle("hidden", !shouldShowProof)
  }
}
