import { Controller } from "@hotwired/stimulus"

// Panier d'accueil : recherche, ajout/retrait de personnes, payeur par défaut, cotisations
// activées seulement avec une adhésion Cirque, total indicatif. Le montant encaissé est celui
// calculé par FrontDesk::Checkout côté serveur.
export default class extends Controller {
  static targets = ["query", "results", "rows", "row", "payer", "donation", "total", "empty", "submit", "error", "paymentMethod", "groupOffers", "groupOffer"]
  static values = { searchUrl: String, peopleUrl: String, newPersonUrl: String, addError: String, initialPersonId: String, initialDonation: Boolean, debounceMs: { type: Number, default: 250 } }

  // Ouvert depuis la fiche membre (?person_id=) : la personne arrive directement dans le panier.
  // Page restaurée par Turbo (retour arrière) : la ligne est déjà là, avec ses choix, on n'y touche pas.
  async connect() {
    const id = this.initialPersonIdValue
    if (!id || this.personIds().includes(id)) return

    await this.add({ params: { id } })
    if (this.initialDonationValue) this.startDonation()
  }

  // « Enregistrer un don » : un donateur n'est pas forcément sur place, sa présence n'est pas cochée d'avance.
  startDonation() {
    this.rowsTarget.querySelectorAll("[data-role='check-in']").forEach((input) => { input.checked = false })
    this.refresh()
    this.donationTarget.scrollIntoView({ block: "center" })
    this.donationTarget.focus({ preventScroll: true })
  }

  disconnect() {
    clearTimeout(this.timeout)
  }

  search() {
    clearTimeout(this.timeout)
    this.timeout = setTimeout(() => {
      const url = new URL(this.searchUrlValue, window.location.origin)
      url.searchParams.set("q", this.queryTarget.value.trim())
      this.personIds().forEach((id) => url.searchParams.append("exclude_ids[]", id))
      this.resultsTarget.src = url.toString()
    }, this.debounceMsValue)
  }

  async add({ params: { id } }) {
    this.errorTarget.hidden = true
    let response
    try {
      response = await fetch(`${this.peopleUrlValue}/${id}`, { headers: { Accept: "text/html" } })
    } catch {
      response = null
    }
    if (!response?.ok) {
      this.errorTarget.textContent = this.addErrorValue
      this.errorTarget.hidden = false
      return
    }

    // Une personne déjà dans le panier (double clic, page restaurée par Turbo) est remplacée, jamais dupliquée.
    const html = await response.text()
    const existing = this.rowsTarget.querySelector(`#front_desk_cart_row_${CSS.escape(String(id))}`)
    if (existing) {
      existing.outerHTML = html
    } else {
      this.rowsTarget.insertAdjacentHTML("beforeend", html)
    }
    this.queryTarget.value = ""
    this.closeResults()
    this.showRow(this.rowsTarget.querySelector(`#front_desk_cart_row_${CSS.escape(String(id))}`))
  }

  // Au clavier, on enchaîne sur la recherche suivante. Au doigt, le clavier de l'écran cacherait
  // la personne ajoutée : on montre sa ligne.
  showRow(row) {
    if (window.matchMedia("(hover: hover)").matches) return this.queryTarget.focus()

    this.queryTarget.blur()
    row?.scrollIntoView({ block: "start" })
  }

  // Fiche rapide dans la zone de résultats : nom prérempli depuis la recherche, contact d'urgence depuis le payeur.
  newPerson() {
    const url = new URL(this.newPersonUrlValue, window.location.origin)
    url.searchParams.set("q", this.queryTarget.value.trim())
    const payer = this.payerTargets.find((input) => input.checked)
    if (payer) url.searchParams.set("payer_id", payer.value)
    this.resultsTarget.src = url.toString()
  }

  closeResults() {
    this.resultsTarget.removeAttribute("src")
    this.resultsTarget.innerHTML = ""
  }

  remove(event) {
    event.target.closest("[data-front-desk-cart-target='row']").remove()
  }

  rowTargetConnected(row) {
    this.refresh()
    // Fiche créée au comptoir : la ligne arrive par Turbo Stream, le nom cherché ne sert plus.
    if (this.hasQueryTarget && this.queryTarget.value) {
      this.queryTarget.value = ""
      this.showRow(row)
    }
  }

  // After a checkout the whole form is replaced by the summary: nothing is left to refresh.
  rowTargetDisconnected() {
    if (this.hasEmptyTarget) this.refresh()
  }

  refresh() {
    this.rowTargets.forEach((row) => this.toggleContributions(row))
    this.ensurePayer()
    this.refreshGroupOffers()

    const empty = this.rowTargets.length === 0
    this.emptyTarget.hidden = !empty
    this.refreshSubmit()
    this.totalTarget.textContent = this.formatEuros(this.totalCents())
  }

  // Rien à régler mais quelqu'un est présent : le passage se résume au pointage.
  refreshSubmit() {
    const selling = this.rowTargets.some((row) => row.querySelector("input[type='radio'][data-price-cents]:checked:not(:disabled):not([value=''])"))
    const checkingIn = this.rowTargets.some((row) => row.querySelector("[data-role='check-in']:checked"))
    const paying = selling || this.donationCents() > 0

    const { payLabel, checkInLabel, offerLabel } = this.submitTarget.dataset
    if (!paying && checkingIn) this.submitTarget.value = checkInLabel
    else this.submitTarget.value = this.offered() ? offerLabel : payLabel
    this.submitTarget.disabled = this.rowTargets.length === 0 || !(paying || checkingIn)
  }

  toggleContributions(row) {
    const membership = row.querySelector("input[name$='[membership_type_id]']:checked")
    const eligible = row.dataset.circusNow === "true" || membership?.dataset.circus === "true"
    const fieldset = row.querySelector("[data-role='contributions']")
    if (!fieldset) return

    fieldset.disabled = !eligible
    // Une cotisation achetée maintenant sert aussi aujourd'hui : le carnet de quelqu'un d'autre ne sert plus.
    const loan = fieldset.querySelector("[data-role='loan']")
    if (loan) {
      const lending = !!fieldset.querySelector("[data-role='loan-choice']:checked")
      loan.hidden = !lending
      loan.querySelector("select").disabled = !lending
    }
    fieldset.querySelector("[data-role='needs-circus']").hidden = eligible
  }

  // Un forfait est proposé quand le panier a exactement son nombre d'adhésions, et qu'il fait payer moins.
  refreshGroupOffers() {
    if (!this.hasGroupOffersTarget) return

    this.groupOfferTargets.forEach((offer) => {
      const { count, cents } = this.groupMemberships(offer)
      const fits = !this.offered() && count === Number(offer.dataset.peopleCount) && cents > Number(offer.dataset.priceCents)
      const input = offer.querySelector("input")
      if (!fits && input.checked) this.groupOffersTarget.querySelector("input[value='']").checked = true
      offer.hidden = input.disabled = !fits
      offer.querySelector("[data-role='usual-price']").textContent = this.formatEuros(cents)
    })
    this.groupOffersTarget.hidden = this.groupOfferTargets.every((offer) => offer.hidden)
  }

  // Les adhésions cochées que ce forfait remplace : combien, et leur prix habituel.
  groupMemberships(offer) {
    const inputs = this.rowTargets.flatMap((row) => [...row.querySelectorAll(`input[data-category-id="${offer.dataset.categoryId}"]:checked`)])
    return { count: inputs.length, cents: inputs.reduce((sum, input) => sum + Number(input.dataset.priceCents), 0) }
  }

  // Ce que le forfait choisi fait gagner.
  groupDiscountCents() {
    const offer = this.groupOfferTargets.find((target) => target.querySelector("input:checked"))
    return offer ? this.groupMemberships(offer).cents - Number(offer.dataset.priceCents) : 0
  }

  ensurePayer() {
    if (this.payerTargets.length === 0 || this.payerTargets.some((input) => input.checked)) return

    this.payerTargets[0].checked = true
  }

  offered() {
    return this.paymentMethodTarget.value === "offered"
  }

  // Offert : les adhésions et cotisations comptent pour zéro.
  totalCents() {
    if (this.offered()) return this.donationCents()

    const items = this.rowTargets
      .flatMap((row) => [...row.querySelectorAll("input[type='radio'][data-price-cents]:checked:not(:disabled)")])
      .reduce((sum, input) => sum + Number(input.dataset.priceCents), 0)

    return items - this.groupDiscountCents() + this.donationCents()
  }

  donationCents() {
    const cents = Math.round(parseFloat((this.donationTarget.value || "0").replace(",", ".")) * 100) || 0
    return Math.max(cents, 0)
  }

  personIds() {
    return this.rowTargets.map((row) => row.querySelector("input[name$='[person_id]']").value)
  }

  formatEuros(cents) {
    return new Intl.NumberFormat("fr-FR", { style: "currency", currency: "EUR" }).format(cents / 100)
  }
}
