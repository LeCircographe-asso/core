import { Controller } from "@hotwired/stimulus"
import { gsap } from "lib/gsap/register"
import { prefersReducedMotion } from "lib/gsap/animation_prefs"

// GSAP animation for <details> sections. The <details> elements work on their own (open,
// close, keyboard, find-in-page): this controller only makes the height slide instead of jump.
// Without JS, or with reduced motion, they simply open and close.
//
//   <div data-controller="accordion">
//     <details>
//       <summary class="accordion-summary" data-action="click->accordion#toggle">…</summary>
//       <div data-accordion-panel>…</div>
//     </details>
//
// The chevron (.accordion-icon) turns in CSS (accordion.css): data-closing makes it turn as soon
// as the closing slide starts, while the <details> is still open.
export default class extends Controller {
  toggle (event) {
    if (prefersReducedMotion()) return

    const details = event.currentTarget.parentElement
    const panel = details.querySelector(":scope > [data-accordion-panel]")
    if (!panel) return

    event.preventDefault()
    gsap.killTweensOf(panel)

    if (details.open && !details.hasAttribute("data-closing")) {
      this.#close(details, panel)
    } else {
      this.#open(details, panel)
    }
  }

  #open (details, panel) {
    const wasClosing = details.hasAttribute("data-closing")
    details.removeAttribute("data-closing")
    details.open = true

    gsap.fromTo(panel,
      { height: wasClosing ? panel.offsetHeight : 0, opacity: wasClosing ? gsap.getProperty(panel, "opacity") : 0, overflow: "hidden" },
      {
        height: "auto",
        opacity: 1,
        duration: 0.38,
        ease: "power2.out",
        onComplete () { gsap.set(panel, { clearProps: "height,overflow,opacity" }) }
      }
    )
  }

  #close (details, panel) {
    details.setAttribute("data-closing", "")

    gsap.to(panel, {
      height: 0,
      opacity: 0,
      overflow: "hidden",
      duration: 0.28,
      ease: "power2.in",
      onComplete () {
        details.open = false
        details.removeAttribute("data-closing")
        gsap.set(panel, { clearProps: "height,overflow,opacity" })
      }
    })
  }
}
