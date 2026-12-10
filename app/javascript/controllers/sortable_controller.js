import { Controller } from "@hotwired/stimulus"
import { gsap, Draggable, Flip } from "lib/gsap/register"
import { prefersReducedMotion } from "lib/gsap/animation_prefs"

// Admin lists in a chosen order (FAQ, partners, board, gallery photos).
//
// Why JS: native drag and drop (draggable="true") does nothing on a touch screen and nothing with
// the keyboard. Here the handle is a real <button>:
// - mouse or finger: drag the handle (GSAP Draggable), the other rows make room (GSAP Flip);
// - keyboard: focus the handle, then the arrows move the row one place (← → too in a grid).
// The new order is saved at once (PATCH url, { ids }) and announced to screen readers.
//
//   <div data-controller="sortable" data-sortable-url-value="…" data-sortable-axis-value="y|xy"
//        data-sortable-moved-text-value="Position %{position} sur %{total}" data-sortable-error-text-value="…">
//     <div class="…list or grid…">
//       <div data-sortable-row data-id="1"> <button data-sortable-handle>…</button> … </div>
//     </div>
//     <p class="sr-only" aria-live="polite" data-sortable-target="status"></p>
//   </div>
export default class extends Controller {
  static targets = ["status"]
  static values = { url: String, axis: { type: String, default: "y" }, movedText: String, errorText: String }

  connect () {
    this.onKey = this.#key.bind(this)
    this.draggables = this.#rows().flatMap((row) => {
      const handle = row.querySelector("[data-sortable-handle]")
      if (!handle) return []
      handle.addEventListener("keydown", this.onKey)
      return Draggable.create(row, this.#dragOptions(row, handle))
    })
  }

  disconnect () {
    this.draggables.forEach(d => d.kill())
    this.#rows().forEach((row) => {
      row.querySelector("[data-sortable-handle]")?.removeEventListener("keydown", this.onKey)
      gsap.killTweensOf(row)
    })
    clearTimeout(this.saveTimer)
  }

  #dragOptions (row, handle) {
    const controller = this
    return {
      type: this.axisValue === "xy" ? "x,y" : "y",
      trigger: handle,
      dragClickables: true, // the handle is a <button>
      autoScroll: 1,
      zIndexBoost: true,
      onPress () {
        gsap.killTweensOf(row)
        controller.startIndex = controller.#rows().indexOf(row)
      },
      onDragStart () { row.setAttribute("data-dragging", "") },
      onDrag () { controller.#follow(this, row) },
      onRelease () {
        row.removeAttribute("data-dragging")
        controller.#settle(row)
        if (controller.#rows().indexOf(row) !== controller.startIndex) controller.#changed(row)
      }
    }
  }

  // Moves the dragged row in the DOM when it passes another row; the others slide into place.
  // Positions come from offsetTop/offsetLeft (layout, without transforms), so rows still sliding
  // do not make the dragged one jump back and forth.
  #follow (draggable, row) {
    const center = {
      x: row.offsetLeft + draggable.x + row.offsetWidth / 2,
      y: row.offsetTop + draggable.y + row.offsetHeight / 2
    }
    const rows = this.#rows()
    const from = rows.indexOf(row)
    const target = rows.find((other, index) => {
      if (other === row) return false
      if (this.axisValue === "xy") {
        return center.x > other.offsetLeft && center.x < other.offsetLeft + other.offsetWidth &&
               center.y > other.offsetTop && center.y < other.offsetTop + other.offsetHeight
      }
      const middle = other.offsetTop + other.offsetHeight / 2
      return index < from ? center.y < middle : center.y > middle
    })
    if (!target) return

    this.#move(row, target, rows.indexOf(target) > from ? "after" : "before")
    draggable.update(false, true) // keeps the row under the pointer after its move in the DOM
  }

  #key (event) {
    const moves = this.axisValue === "xy"
      ? { ArrowLeft: -1, ArrowUp: -1, ArrowRight: 1, ArrowDown: 1 }
      : { ArrowUp: -1, ArrowDown: 1 }
    const step = moves[event.key]
    if (!step) return
    event.preventDefault()

    const handle = event.currentTarget
    const row = handle.closest("[data-sortable-row]")
    const rows = this.#rows()
    const target = rows[rows.indexOf(row) + step]
    if (!target) return

    this.#move(row, target, step > 0 ? "after" : "before", { withSelf: true })
    handle.focus({ preventScroll: true }) // a node moved in the DOM loses focus
    handle.scrollIntoView({ block: "nearest" })
    this.#changed(row)
  }

  #move (row, target, where, { withSelf = false } = {}) {
    const animated = withSelf ? this.#rows() : this.#rows().filter(r => r !== row)
    const state = Flip.getState(animated)
    target[where](row)
    Flip.from(state, { duration: prefersReducedMotion() ? 0 : 0.25, ease: "power2.out" })
  }

  // Back from where the pointer left it to its new place.
  #settle (row) {
    if (prefersReducedMotion()) return gsap.set(row, { clearProps: "transform,zIndex" })
    gsap.to(row, { x: 0, y: 0, duration: 0.2, ease: "power2.out", clearProps: "transform,zIndex" })
  }

  #changed (row) {
    const rows = this.#rows()
    rows.forEach((r, i) => {
      const number = r.querySelector("[data-sortable-number]")
      if (number) number.textContent = i + 1
    })
    this.#announce(this.movedTextValue.replace("%{position}", rows.indexOf(row) + 1).replace("%{total}", rows.length))

    // Keyboard moves come one per key press: save once the row has stopped moving.
    clearTimeout(this.saveTimer)
    this.saveTimer = setTimeout(() => this.#save(), 400)
  }

  async #save () {
    try {
      const response = await fetch(this.urlValue, {
        method: "PATCH",
        headers: {
          "Content-Type": "application/json",
          "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]')?.content
        },
        body: JSON.stringify({ ids: this.#rows().map(r => r.dataset.id) })
      })
      if (!response.ok) throw new Error(response.status)
    } catch {
      this.#announce(this.errorTextValue, { visible: true })
    }
  }

  // Positions are for screen readers only; a failed save is shown to everyone.
  #announce (text, { visible = false } = {}) {
    if (!this.hasStatusTarget || !text) return
    this.statusTarget.textContent = text
    this.statusTarget.classList.toggle("sr-only", !visible)
  }

  #rows () {
    return [...this.element.querySelectorAll("[data-sortable-row]")]
  }
}
