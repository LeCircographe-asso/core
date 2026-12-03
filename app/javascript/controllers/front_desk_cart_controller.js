import { Controller } from "@hotwired/stimulus"

// Panier d'accueil : recherche, ajout/retrait de personnes, payeur par défaut, cotisations
// activées seulement avec une adhésion Cirque, total indicatif. Le montant encaissé est celui
// calculé par FrontDesk::Checkout côté serveur.
export default class extends Controller {
  static targets = ["query", "results", "rows", "row", "payer", "donation", "total", "empty", "submit", "error"]
  static values = { searchUrl: String, peopleUrl: String, newPersonUrl: String, addError: String, initialPersonId: String, debounceMs: { type: Number, default: 250 } }

  // Ouvert depuis la fiche membre (?person_id=) : la personne arrive directement dans le panier.
  // Page restaurée par Turbo (retour arrière) : la ligne est déjà là, avec ses choix, on n'y touche pas.
  connect() {
    const id = this.initialPersonIdValue
    if (id && !this.personIds().includes(id)) this.add({ params: { id } })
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
    this.queryTarget.focus()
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

  rowTargetConnected() {
    this.refresh()
  }

  // After a checkout the whole form is replaced by the summary: nothing is left to refresh.
  rowTargetDisconnected() {
    if (this.hasEmptyTarget) this.refresh()
  }

  refresh() {
    this.rowTargets.forEach((row) => this.toggleContributions(row))
    this.ensurePayer()

    const empty = this.rowTargets.length === 0
    this.emptyTarget.hidden = !empty
    this.submitTarget.disabled = empty
    this.totalTarget.textContent = this.formatEuros(this.totalCents())
  }

  toggleContributions(row) {
    const membership = row.querySelector("input[name$='[membership_type_id]']:checked")
    const eligible = row.dataset.circusNow === "true" || membership?.dataset.circus === "true"
    const fieldset = row.querySelector("[data-role='contributions']")
    if (!fieldset) return

    fieldset.disabled = !eligible
    fieldset.querySelector("[data-role='needs-circus']").hidden = eligible
  }

  ensurePayer() {
    if (this.payerTargets.length === 0 || this.payerTargets.some((input) => input.checked)) return

    this.payerTargets[0].checked = true
  }

  totalCents() {
    const items = this.rowTargets
      .flatMap((row) => [...row.querySelectorAll("input[type='radio'][data-price-cents]:checked:not(:disabled)")])
      .reduce((sum, input) => sum + Number(input.dataset.priceCents), 0)
    const donation = Math.round(parseFloat((this.donationTarget.value || "0").replace(",", ".")) * 100) || 0

    return items + Math.max(donation, 0)
  }

  personIds() {
    return this.rowTargets.map((row) => row.querySelector("input[name$='[person_id]']").value)
  }

  formatEuros(cents) {
    return new Intl.NumberFormat("fr-FR", { style: "currency", currency: "EUR" }).format(cents / 100)
  }
}
