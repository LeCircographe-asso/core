import { Controller } from "@hotwired/stimulus"

// Search as you type, the same on every back-office list. The form targets a <turbo-frame> that
// holds the results only (data-turbo-frame on the form): the field is never redrawn, so typing is
// never interrupted. Enter and the button keep working without this script.
export default class extends Controller {
  static values = { debounceMs: { type: Number, default: 300 }, min: { type: Number, default: 2 } }

  disconnect() {
    clearTimeout(this.timeout)
  }

  search(event) {
    clearTimeout(this.timeout)
    const field = event.target
    this.timeout = setTimeout(() => {
      const length = field.value.trim().length
      if ((length === 0 || length >= this.minValue) && field.form.checkValidity()) field.form.requestSubmit()
    }, this.debounceMsValue)
  }
}
