import { Controller } from "@hotwired/stimulus"

// Carrousel en scroll-snap (style : app/assets/tailwind/components/carousel.css).
// Le défilement lui-même est celui du navigateur (doigt, pavé tactile, clavier) ; ici seulement :
// - les flèches avancent ou reculent d'une carte, et repartent au début / à la fin aux extrémités ;
// - les points de pagination (cible "dots", facultative), un par position possible ;
// - data-static sur le carrousel quand tout tient à l'écran, pour cacher flèches et points.
export default class extends Controller {
  static targets = ["track", "dots"]

  connect() {
    this.update = this.update.bind(this)
    this.trackTarget.addEventListener("scroll", this.update, { passive: true })
    this.resizeObserver = new ResizeObserver(() => this.refresh())
    this.resizeObserver.observe(this.trackTarget)
  }

  disconnect() {
    this.trackTarget.removeEventListener("scroll", this.update)
    this.resizeObserver?.disconnect()
  }

  next() {
    if (this.position >= this.lastPosition) this.goTo(0)
    else this.goTo(this.position + 1)
  }

  prev() {
    if (this.position <= 0) this.goTo(this.lastPosition)
    else this.goTo(this.position - 1)
  }

  goTo(position) {
    this.trackTarget.scrollTo({ left: Math.min(position * this.step, this.maxScroll) })
  }

  // Distance between the starts of two cards (card width + gap).
  get step() {
    const [first, second] = this.trackTarget.children
    if (!first) return 1
    return second ? second.offsetLeft - first.offsetLeft : first.offsetWidth
  }

  get maxScroll() {
    return this.trackTarget.scrollWidth - this.trackTarget.clientWidth
  }

  get lastPosition() {
    return Math.ceil(this.maxScroll / this.step - 0.01)
  }

  get position() {
    if (this.trackTarget.scrollLeft >= this.maxScroll - 1) return this.lastPosition
    return Math.round(this.trackTarget.scrollLeft / this.step)
  }

  refresh() {
    const isStatic = this.maxScroll <= 1
    this.element.toggleAttribute("data-static", isStatic)

    if (this.hasDotsTarget && this.dotsTarget.children.length !== this.lastPosition + 1) {
      this.dotsTarget.replaceChildren(
        ...Array.from({ length: isStatic ? 0 : this.lastPosition + 1 }, (_, index) => {
          const dot = document.createElement("button")
          dot.type = "button"
          dot.className = "carousel-dot"
          dot.setAttribute("aria-label", `${index + 1} / ${this.lastPosition + 1}`)
          dot.addEventListener("click", () => this.goTo(index))
          return dot
        })
      )
    }

    this.update()
  }

  update() {
    if (!this.hasDotsTarget) return

    const current = this.position
    Array.from(this.dotsTarget.children).forEach((dot, index) => {
      dot.setAttribute("aria-current", index === current ? "true" : "false")
    })
  }
}
