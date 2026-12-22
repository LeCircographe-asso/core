import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  connect() {
    // Raccourci clavier Ctrl+K pour focus sur la recherche
    this.boundKeydown = this.handleKeydown.bind(this)
    document.addEventListener('keydown', this.boundKeydown)
    // The search as you type is the shared live-search controller: it reloads the results only.
  }

  disconnect() {
    document.removeEventListener('keydown', this.boundKeydown)
  }

  handleKeydown(event) {
    if (event.ctrlKey && event.key === 'k') {
      event.preventDefault()
      const searchInput = this.element.querySelector('#search')
      if (searchInput) {
        searchInput.focus()
      }
    }
  }

  clearSearch() {
    const searchInput = this.element.querySelector('#search')
    if (searchInput) {
      searchInput.value = ''
      searchInput.focus()
      const form = this.element.querySelector('form')
      if (form) {
        form.requestSubmit()
      }
    }
  }
}
