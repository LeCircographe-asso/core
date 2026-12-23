import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["searchInput", "hiddenSearch"]
  static values = { debounceMs: { type: Number, default: 300 } }

  connect() {
    this.boundHandleGlobalKeydown = this.handleGlobalKeydown.bind(this)
    document.addEventListener("keydown", this.boundHandleGlobalKeydown)
  }

  disconnect() {
    document.removeEventListener("keydown", this.boundHandleGlobalKeydown)
    if (this.searchTimeout) clearTimeout(this.searchTimeout)
  }

  debouncedSearch(event) {
    if (this.searchTimeout) clearTimeout(this.searchTimeout)

    this.searchTimeout = setTimeout(() => {
      this.syncSearchValue()
      const valueLength = event.target.value.length
      if (valueLength >= 2 || valueLength === 0) {
        event.target.form.requestSubmit()
      }
    }, this.debounceMsValue)
  }

  // Empties the field and reloads the results only, like typing does.
  clearSearch(event) {
    event.preventDefault()
    if (this.searchTimeout) clearTimeout(this.searchTimeout)
    if (!this.hasSearchInputTarget) return

    this.searchInputTarget.value = ""
    this.syncSearchValue()
    this.searchInputTarget.form.requestSubmit()
    this.searchInputTarget.focus()
  }

  handleGlobalKeydown(event) {
    if ((event.ctrlKey || event.metaKey) && event.key === "k") {
      event.preventDefault()
      if (this.hasSearchInputTarget) this.searchInputTarget.focus()
    }
  }

  syncSearchValue() {
    if (!this.hasSearchInputTarget || !this.hasHiddenSearchTarget) return

    this.hiddenSearchTarget.value = this.searchInputTarget.value
  }
}
