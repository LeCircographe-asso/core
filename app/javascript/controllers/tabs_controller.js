import { Controller } from "@hotwired/stimulus"

// Connects to data-controller="tabs"
export default class extends Controller {
  static targets = ["trigger", "panel"]
  static values = { initial: String, useHash: Boolean }
  static classes = ["active", "inactive"]

  connect() {
    const initialName = this.initialValue || this.defaultName
    const hashName = this.useHashValue ? this.nameFromHash() : null
    this.show(hashName || initialName)
  }

  select(event) {
    event.preventDefault()
    const name = event.currentTarget.dataset.tabsNameValue
    this.show(name)
    if (this.useHashValue) {
      window.location.hash = name
    }
  }

  // Only the selected tab is reached with Tab; the arrow keys go from one tab to the next.
  move(event) {
    const last = this.triggerTargets.length - 1
    const index = this.triggerTargets.indexOf(event.currentTarget)
    const target = {
      ArrowRight: index === last ? 0 : index + 1,
      ArrowLeft: index === 0 ? last : index - 1,
      Home: 0,
      End: last
    }[event.key]
    if (target === undefined) return

    event.preventDefault()
    this.triggerTargets[target].focus()
    this.triggerTargets[target].click()
  }

  show(name) {
    this.triggerTargets.forEach(trigger => {
      const selected = trigger.dataset.tabsNameValue === name
      this.activeClassesList.forEach(className => trigger.classList.toggle(className, selected))
      this.inactiveClassesList.forEach(className => trigger.classList.toggle(className, !selected))
      trigger.setAttribute("aria-selected", selected)
      trigger.setAttribute("tabindex", selected ? "0" : "-1")
    })

    this.panelTargets.forEach(panel => {
      const selected = panel.dataset.tabsNameValue === name
      panel.classList.toggle("hidden", !selected)
      panel.setAttribute("aria-hidden", (!selected).toString())
    })
  }

  get defaultName() {
    return this.triggerTargets[0]?.dataset.tabsNameValue
  }

  nameFromHash() {
    const hash = window.location.hash.replace("#", "")
    if (!hash) return null
    const names = this.triggerTargets.map(trigger => trigger.dataset.tabsNameValue)
    return names.includes(hash) ? hash : null
  }

  get activeClassesList() {
    return this.hasActiveClass ? this.activeClass.split(" ").filter(Boolean) : []
  }

  get inactiveClassesList() {
    return this.hasInactiveClass ? this.inactiveClass.split(" ").filter(Boolean) : []
  }
}
