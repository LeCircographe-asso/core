import { Controller } from "@hotwired/stimulus"

// Liste réordonnable de l'admin (admin/shared/sortable_list + list_row sortable: true) :
// glisser à la souris, ou ↑ ↓ au doigt et au clavier. Chaque changement envoie le nouvel ordre au serveur.
export default class extends Controller {
  static values = { url: String, movedMessage: String, failedMessage: String }
  static targets = ["status"]

  connect() {
    this._dragging = null
    this._renumber()
  }

  dragstart(event) {
    this._dragging = event.currentTarget
    event.dataTransfer.effectAllowed = "move"
    requestAnimationFrame(() => event.currentTarget.classList.add("opacity-40"))
  }

  dragend(event) {
    event.currentTarget.classList.remove("opacity-40")
    this._clearIndicators()
    this._dragging = null
  }

  dragover(event) {
    if (!this._dragging) return
    event.preventDefault()
    event.dataTransfer.dropEffect = "move"
    const target = this._row(event)
    if (target && target !== this._dragging) {
      this._clearIndicators()
      target.classList.add("ring-1", "ring-inset", "ring-brand-primary/50", "bg-brand-primary/[0.03]")
    }
  }

  dragleave(event) {
    const target = this._row(event)
    if (target) this._clearIndicators()
  }

  drop(event) {
    event.preventDefault()
    const target = this._row(event)
    this._clearIndicators()
    if (!target || target === this._dragging || !this._dragging) return

    const rows = this._rows()
    const from = rows.indexOf(this._dragging)
    const to   = rows.indexOf(target)
    if (from < to) target.after(this._dragging)
    else           target.before(this._dragging)

    this._renumber()
    this._persist()
  }

  moveUp(event) {
    this._move(event.currentTarget, -1)
  }

  moveDown(event) {
    this._move(event.currentTarget, 1)
  }

  _move(button, step) {
    const row = button.closest("[data-sortable-row]")
    const rows = this._rows()
    const neighbour = rows[rows.indexOf(row) + step]
    if (!neighbour) return

    if (step < 0) neighbour.before(row)
    else          neighbour.after(row)

    this._renumber()
    this._persist()
    // Déplacer la ligne fait perdre le focus : on le rend au bouton, ou à l'autre flèche s'il est désormais désactivé.
    const other = row.querySelector(`[data-sortable-move="${step < 0 ? "down" : "up"}"]`)
    ;(button.disabled ? other : button)?.focus()
    this._announce(this.movedMessageValue
      .replace("%{position}", this._rows().indexOf(row) + 1)
      .replace("%{count}", rows.length))
  }

  _row(event) {
    return event.target.closest("[data-sortable-row]")
  }

  _rows() {
    return [...this.element.querySelectorAll("[data-sortable-row]")]
  }

  _clearIndicators() {
    this._rows().forEach(r => r.classList.remove("ring-1", "ring-inset", "ring-brand-primary/50", "bg-brand-primary/[0.03]"))
  }

  _renumber() {
    const rows = this._rows()
    rows.forEach((row, i) => {
      const el = row.querySelector("[data-sortable-number]")
      if (el) el.textContent = i + 1
      const up = row.querySelector('[data-sortable-move="up"]')
      const down = row.querySelector('[data-sortable-move="down"]')
      if (up) up.disabled = i === 0
      if (down) down.disabled = i === rows.length - 1
    })
  }

  _announce(message) {
    if (this.hasStatusTarget && message) this.statusTarget.textContent = message
  }

  // Si l'enregistrement échoue, on recharge la page : l'ordre affiché redevient celui du serveur.
  _persist() {
    const ids = this._rows().map(r => r.dataset.id)
    fetch(this.urlValue, {
      method: "PATCH",
      headers: {
        "Content-Type": "application/json",
        "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]')?.content
      },
      body: JSON.stringify({ ids })
    }).then(response => {
      if (!response.ok) throw new Error(response.status)
    }).catch(() => {
      this._announce(this.failedMessageValue)
      window.Turbo ? window.Turbo.visit(window.location.href, { action: "replace" }) : window.location.reload()
    })
  }
}
