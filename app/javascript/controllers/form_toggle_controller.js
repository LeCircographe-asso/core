import { Controller } from "@hotwired/stimulus"

// Admin "new member" form: shows the web account fields and the newsletter note according to
// their checkboxes, and makes the email required when either needs one. This stays in JS: CSS
// can show or hide a block (:has), but it cannot make a field required.
//   data-action="change->form-toggle#refresh" on both checkboxes
export default class extends Controller {
  static targets = ["webAccountFields", "emailField", "newsletterNote"]

  connect() {
    this.refresh()
  }

  refresh() {
    const webAccountChecked = this.webAccountCheckbox?.checked || false
    const newsletterChecked = this.newsletterCheckbox?.checked || false

    if (this.hasWebAccountFieldsTarget) {
      this.webAccountFieldsTarget.classList.toggle("hidden", !webAccountChecked)
    }

    if (this.hasNewsletterNoteTarget) {
      this.newsletterNoteTarget.classList.toggle("hidden", !newsletterChecked)
    }

    if (this.hasEmailFieldTarget) {
      this.emailFieldTarget.required = webAccountChecked || newsletterChecked
    }
  }

  // type="checkbox" matters: Rails writes a hidden input with the same name just before each
  // checkbox (so an unchecked box still sends "0"), and a plain name selector finds that one.
  get webAccountCheckbox() {
    return this.element.querySelector('input[type="checkbox"][name="member[create_web_account]"]')
  }

  get newsletterCheckbox() {
    return this.element.querySelector('input[type="checkbox"][name="member[person][newsletter_subscribed]"]')
  }
}
