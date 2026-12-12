import { Controller } from "@hotwired/stimulus"

// Lightbox pour grilles d'images (ex: galerie photo).
// data-controller="lightbox" sur le conteneur ; chaque vignette déclenche
// data-action="lightbox#open" avec data-lightbox-src-param/data-lightbox-alt-param.
// La cible "dialog" est une <dialog class="modal modal-fullscreen"> : Échap, le focus et le
// blocage du défilement sont gérés par le navigateur et modal.css.
export default class extends Controller {
  static targets = ["dialog", "image", "counter"]

  connect() {
    this.items = Array.from(
      this.element.querySelectorAll("[data-lightbox-src-param]")
    ).map((el) => ({
      src: el.dataset.lightboxSrcParam,
      alt: el.dataset.lightboxAltParam || ""
    }))
    this.currentIndex = 0
  }

  open(event) {
    const index = Number(event.params.index)
    if (Number.isNaN(index)) return

    this.currentIndex = index
    this.render()
    if (!this.dialogTarget.open) this.dialogTarget.showModal()
  }

  close() {
    this.dialogTarget.close()
  }

  // Runs on the dialog's "close" event, whatever closed it.
  reset() {
    this.imageTarget.removeAttribute("src")
  }

  next() {
    this.currentIndex = (this.currentIndex + 1) % this.items.length
    this.render()
  }

  prev() {
    this.currentIndex = (this.currentIndex - 1 + this.items.length) % this.items.length
    this.render()
  }

  render() {
    const item = this.items[this.currentIndex]
    if (!item) return

    this.imageTarget.src = item.src
    this.imageTarget.alt = item.alt

    if (this.hasCounterTarget) {
      this.counterTarget.textContent = `${this.currentIndex + 1} / ${this.items.length}`
    }
  }

  navigate(event) {
    if (event.key === "ArrowRight") this.next()
    else if (event.key === "ArrowLeft") this.prev()
  }
}
