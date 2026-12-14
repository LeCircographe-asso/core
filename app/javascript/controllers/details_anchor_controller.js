import { Controller } from "@hotwired/stimulus"

// Ouvre la question visée par l'ancre de l'adresse (/adhesion#horaires) : le navigateur fait défiler
// jusqu'au <details>, mais le laisse fermé. Sur /faq, faq_search s'en charge déjà (avec la recherche).
export default class extends Controller {
  connect () {
    this.onHashChange = () => this.#openFromHash()
    window.addEventListener("hashchange", this.onHashChange)
    this.#openFromHash()
  }

  disconnect () {
    window.removeEventListener("hashchange", this.onHashChange)
  }

  #openFromHash () {
    const id = decodeURIComponent(window.location.hash.slice(1))
    if (!id) return
    const details = this.element.querySelector(`details[id="${CSS.escape(id)}"]`)
    if (!details) return
    details.open = true
    details.scrollIntoView({ block: "start" })
  }
}
