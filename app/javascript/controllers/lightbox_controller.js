import { Controller } from "@hotwired/stimulus"
import { gsap, Observer } from "lib/gsap/register"
import { prefersReducedMotion } from "lib/gsap/animation_prefs"

// Lightbox pour grilles d'images (ex: galerie photo).
// data-controller="lightbox" sur le conteneur ; chaque vignette déclenche
// data-action="lightbox#open" avec data-lightbox-src-param/data-lightbox-alt-param.
// La cible "dialog" est une <dialog class="modal modal-fullscreen"> : Échap, le focus et le
// blocage du défilement sont gérés par le navigateur et modal.css.
//
// Ce que GSAP ajoute (sans JS ou avec « mouvement réduit », la photo s'ouvre et se ferme d'un coup) :
// - la photo grandit depuis sa vignette et y retourne à la fermeture. La vignette est un carré
//   recadré, la photo garde ses proportions : on part de la photo à l'échelle de la vignette,
//   recadrée comme elle (clip-path), puis on la déroule ;
// - au doigt, balayer la photo passe à la suivante ou à la précédente (GSAP Observer).
const OPEN = { duration: 0.5, ease: "power3.out" }
const CLOSE = { duration: 0.35, ease: "power2.inOut" }
const SWIPE_PX = 50

export default class extends Controller {
  static targets = ["dialog", "image", "counter"]

  connect() {
    this.thumbs = Array.from(this.element.querySelectorAll("[data-lightbox-src-param]"))
    this.items = this.thumbs.map((el) => ({
      src: el.dataset.lightboxSrcParam,
      alt: el.dataset.lightboxAltParam || ""
    }))
    this.currentIndex = 0

    // The full photo starts loading as soon as the pointer or the focus reaches its thumbnail.
    this.preload = (event) => { new Image().src = event.currentTarget.dataset.lightboxSrcParam }
    this.thumbs.forEach((thumb) => {
      thumb.addEventListener("pointerenter", this.preload, { once: true })
      thumb.addEventListener("focus", this.preload, { once: true })
    })

    this.swipe = Observer.create({
      target: this.dialogTarget,
      type: "touch",
      onRelease: (self) => {
        const dx = self.x - self.startX
        if (Math.abs(dx) < SWIPE_PX || Math.abs(dx) < Math.abs(self.y - self.startY)) return
        dx < 0 ? this.next() : this.prev()
      }
    })
  }

  disconnect() {
    this.thumbs.forEach((thumb) => {
      thumb.removeEventListener("pointerenter", this.preload)
      thumb.removeEventListener("focus", this.preload)
    })
    this.swipe?.kill()
    gsap.killTweensOf(this.imageTarget)
  }

  async open(event) {
    const index = Number(event.params.index)
    if (Number.isNaN(index)) return

    this.currentIndex = index
    this.render()
    if (this.dialogTarget.open) return
    this.dialogTarget.showModal()
    if (!this.#animated) return

    const token = this.#token()
    gsap.set(this.imageTarget, { opacity: 0 })
    await this.#loaded()
    if (token !== this.token) return

    const from = this.#thumbnailPose()
    gsap.set(this.imageTarget, { opacity: 1 })
    if (from) gsap.fromTo(this.imageTarget, from, { ...this.#restingPose(), ...OPEN, onComplete: () => this.#clear() })
  }

  close() {
    if (!this.dialogTarget.open || this.closing) return
    gsap.killTweensOf(this.imageTarget)
    const to = this.#animated && this.imageTarget.complete && this.#thumbnailPose()
    if (!to) return this.dialogTarget.close()

    this.closing = true
    this.#token()
    this.dialogTarget.toggleAttribute("data-closing", true)
    gsap.fromTo(this.imageTarget, this.#restingPose(), {
      ...to,
      ...CLOSE,
      onComplete: () => this.dialogTarget.close()
    })
  }

  // Échap : same animated close as the × button.
  cancel(event) {
    event.preventDefault()
    this.close()
  }

  // A click on the dark background (the <dialog> itself) closes with the animation; the generic
  // handler of modal_dialogs.js would close at once.
  backdrop(event) {
    if (event.target !== this.dialogTarget) return
    event.stopPropagation()
    this.close()
  }

  // Runs on the dialog's "close" event, whatever closed it. The dialog still fades out for 200 ms
  // after that (modal.css): the image is hidden first, or the photo would jump back to full size
  // and then show as a broken image with its alt text while the dialog disappears.
  reset() {
    this.#token()
    this.closing = false
    this.dialogTarget.removeAttribute("data-closing")
    gsap.killTweensOf(this.imageTarget)
    this.imageTarget.hidden = true
    this.#clear()
    this.imageTarget.removeAttribute("src")
  }

  next() {
    this.currentIndex = (this.currentIndex + 1) % this.items.length
    this.render()
    this.#slideIn(1)
  }

  prev() {
    this.currentIndex = (this.currentIndex - 1 + this.items.length) % this.items.length
    this.render()
    this.#slideIn(-1)
  }

  render() {
    const item = this.items[this.currentIndex]
    if (!item) return

    this.imageTarget.src = item.src
    this.imageTarget.alt = item.alt
    this.imageTarget.hidden = false

    if (this.hasCounterTarget) {
      this.counterTarget.textContent = `${this.currentIndex + 1} / ${this.items.length}`
    }
  }

  navigate(event) {
    if (event.key === "ArrowRight") this.next()
    else if (event.key === "ArrowLeft") this.prev()
  }

  // The new photo comes in from the side it was asked from.
  async #slideIn(direction) {
    if (!this.#animated || this.closing) return
    const token = this.#token()
    gsap.killTweensOf(this.imageTarget)
    this.#clear()
    gsap.set(this.imageTarget, { opacity: 0 })
    await this.#loaded()
    if (token !== this.token) return
    gsap.fromTo(this.imageTarget, { x: 60 * direction, opacity: 0 }, { x: 0, opacity: 1, duration: 0.3, ease: "power2.out", onComplete: () => this.#clear() })
  }

  // Transform + clip that put the photo exactly over its thumbnail: scaled to cover it, centred
  // on it, cropped to its box and corners. null when the thumbnail is out of view.
  #thumbnailPose() {
    const thumb = this.thumbs[this.currentIndex]?.querySelector("img")
    if (!thumb) return null
    const t = thumb.getBoundingClientRect()
    if (t.bottom < 0 || t.top > window.innerHeight || t.width === 0) return null

    gsap.set(this.imageTarget, { clearProps: "transform,clipPath" })
    const r = this.imageTarget.getBoundingClientRect()
    if (r.width === 0 || r.height === 0) return null

    const scale = Math.max(t.width / r.width, t.height / r.height)
    const insetX = (r.width - t.width / scale) / 2
    const insetY = (r.height - t.height / scale) / 2
    const radius = parseFloat(getComputedStyle(thumb.parentElement).borderRadius) || 0
    return {
      x: t.left + t.width / 2 - (r.left + r.width / 2),
      y: t.top + t.height / 2 - (r.top + r.height / 2),
      scale,
      clipPath: `inset(${insetY}px ${insetX}px ${insetY}px ${insetX}px round ${radius / scale}px)`
    }
  }

  // The photo where it sits in the lightbox, with a clip GSAP can tween from or to ("none" can't be).
  #restingPose() {
    const radius = parseFloat(getComputedStyle(this.imageTarget).borderRadius) || 0
    return { x: 0, y: 0, scale: 1, opacity: 1, clipPath: `inset(0px 0px 0px 0px round ${radius}px)` }
  }

  #loaded() {
    const image = this.imageTarget
    if (image.complete && image.naturalWidth > 0) return Promise.resolve()
    return image.decode().catch(() => {})
  }

  #clear() {
    gsap.set(this.imageTarget, { clearProps: "transform,clipPath,opacity" })
  }

  // Each open, slide or close takes a new token: an older one still waiting for its photo
  // to load gives up instead of animating over the new state.
  #token() {
    this.token = (this.token || 0) + 1
    return this.token
  }

  get #animated() {
    return !prefersReducedMotion()
  }
}
