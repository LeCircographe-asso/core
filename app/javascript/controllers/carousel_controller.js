import { Controller } from "@hotwired/stimulus"
import { gsap, Draggable } from "lib/gsap/register"
import { prefersReducedMotion } from "lib/gsap/animation_prefs"

// Only a real mouse drags with GSAP: fingers and trackpads keep the browser's native scroll.
const MOUSE_POINTER = "(hover: hover) and (pointer: fine)"
// A mouse drag shorter than this goes back to the card it started from.
const DRAG_THRESHOLD = 40

// Carrousel en scroll-snap (style : app/assets/tailwind/components/carousel.css).
// Le défilement au doigt, au pavé tactile et au clavier est celui du navigateur ; ici :
// - glisser à la souris (GSAP Draggable), qui se pose ensuite sur la carte la plus proche
//   dans le sens du geste ;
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

    this.toggleDrag = this.toggleDrag.bind(this)
    this.mouseQuery = window.matchMedia(MOUSE_POINTER)
    this.mouseQuery.addEventListener("change", this.toggleDrag)
    this.toggleDrag()
  }

  disconnect() {
    this.trackTarget.removeEventListener("scroll", this.update)
    this.resizeObserver?.disconnect()
    this.mouseQuery.removeEventListener("change", this.toggleDrag)
    this.destroyDrag()
  }

  toggleDrag() {
    if (this.mouseQuery.matches) this.createDrag()
    else this.destroyDrag()
  }

  // Draggable moves an invisible proxy; we copy its offset onto the track's scrollLeft. Dragging
  // the track itself would make Draggable wrap the slides in an extra element.
  createDrag() {
    if (this.draggable) return

    const controller = this
    const track = this.trackTarget
    let startScroll = 0

    this.draggable = Draggable.create(document.createElement("div"), {
      trigger: track,
      type: "x",
      dragClickables: true,
      minimumMovement: 6,
      cursor: "grab",
      activeCursor: "grabbing",
      onPress() {
        gsap.killTweensOf(track)
        startScroll = track.scrollLeft
        track.classList.add("is-dragging")
      },
      onDrag() {
        track.scrollLeft = startScroll - (this.x - this.startX)
      },
      onRelease() {
        controller.settle(startScroll)
      }
    })[0]

    if (this.element.hasAttribute("data-static")) this.draggable.disable()
  }

  destroyDrag() {
    gsap.killTweensOf(this.trackTarget)
    this.trackTarget.classList.remove("is-dragging")
    this.draggable?.kill()
    this.draggable = null
  }

  // After a mouse drag: move to the next card in the drag direction, or back to the start card
  // for a short drag, then hand the track back to scroll-snap.
  settle(startScroll) {
    const track = this.trackTarget
    const moved = track.scrollLeft - startScroll
    const done = () => track.classList.remove("is-dragging")

    if (Math.abs(moved) < 1) return done()

    const exact = track.scrollLeft / this.step
    let position = Math.round(startScroll / this.step)
    if (moved > DRAG_THRESHOLD) position = Math.ceil(exact)
    else if (moved < -DRAG_THRESHOLD) position = Math.floor(exact)

    position = gsap.utils.clamp(0, this.lastPosition, position)
    const target = Math.min(position * this.step, this.maxScroll)

    if (prefersReducedMotion()) {
      track.scrollLeft = target
      return done()
    }

    gsap.to(track, { scrollLeft: target, duration: 0.45, ease: "power3.out", overwrite: true, onComplete: done })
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
    if (isStatic) this.draggable?.disable()
    else this.draggable?.enable()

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
