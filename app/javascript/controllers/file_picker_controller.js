import { Controller } from "@hotwired/stimulus"

// Writes the chosen file name next to our button (file_picker helper). The browser only writes it
// inside its own field, next to a text in its own language: CSS cannot read it.
export default class extends Controller {
  static targets = ["name"]
  static values = { many: String, none: String }

  // The browser can restore a chosen file when the page is shown again.
  connect() {
    this.show()
  }

  show() {
    const files = this.element.querySelector("input[type=file]").files

    this.nameTarget.textContent =
      files.length > 1 ? this.manyValue.replace("%{count}", files.length) : files[0]?.name ?? this.noneValue
  }
}
