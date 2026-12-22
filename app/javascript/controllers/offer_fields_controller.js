import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["paymentMethod", "offerReason", "offerReasonInput", "donationPaymentMethod"]

  connect() {
    this.refresh()
  }

  refresh() {
    const offered = this.paymentMethodTarget.value === "offered"

    if (this.hasOfferReasonTarget) {
      this.offerReasonTarget.classList.toggle("hidden", !offered)
    }

    // Offert : le don éventuel reste de l'argent reçu, on demande comment il est réglé.
    if (this.hasDonationPaymentMethodTarget) {
      this.donationPaymentMethodTarget.classList.toggle("hidden", !offered)
    }

    if (this.hasOfferReasonInputTarget) {
      this.offerReasonInputTarget.required = offered
    }
  }
}
