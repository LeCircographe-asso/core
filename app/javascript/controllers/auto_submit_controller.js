import { Controller } from "@hotwired/stimulus"

// Replaces inline onchange handlers, which the CSP blocks.
export default class extends Controller {
  submit (event) {
    event.target.form.requestSubmit()
  }
}
