/**
 * Apparitions au défilement des pages publiques (GSAP ScrollTrigger). Le seul système de
 * révélation du site : sans JS, ou avec « mouvement réduit », tout est affiché tout de suite
 * (rien n'est caché en CSS).
 *
 *   data-gsap-reveal                 ses blocs montent l'un après l'autre : data-gsap-reveal-item,
 *                                    sinon ses enfants directs. data-gsap-reveal-y="8" règle la distance.
 *   data-gsap-reveal="self"          le bloc lui-même monte ; plusieurs blocs entrant ensemble
 *                                    s'enchaînent (ScrollTrigger.batch).
 *   data-gsap-reveal-line            dans un bloc révélé : trait qui se déroule depuis le centre.
 */
import { prefersReducedMotion } from "lib/gsap/animation_prefs"
import { gsap, gsapScoped, ScrollTrigger } from "lib/gsap/register"

const START = "top 90%"

document.addEventListener("turbo:load", initPublicReveals)
document.addEventListener("turbo:frame-load", () => {
  if ("onscrollend" in window) {
    window.addEventListener("scrollend", () => ScrollTrigger.refresh(), { once: true })
  } else {
    setTimeout(() => ScrollTrigger.refresh(), 300)
  }
})

function initPublicReveals () {
  const groups = [...document.querySelectorAll("[data-gsap-reveal]:not([data-gsap-reveal='self'])")]
  const selves = [...document.querySelectorAll("[data-gsap-reveal='self']")]
  if (groups.length === 0 && selves.length === 0) return
  if (prefersReducedMotion()) return

  gsapScoped(() => {
    gsap.set(document.querySelectorAll("[data-gsap-reveal] [data-gsap-reveal-line]"), { scaleX: 0 })

    groups.forEach((root) => {
      const targets = resolveTargets(root)
      if (targets.length === 0) return

      gsap.set(targets, { opacity: 0, y: Number(root.dataset.gsapRevealY || 36) })
      ScrollTrigger.create({
        trigger: root,
        start: START,
        once: true,
        onEnter: () => {
          gsap.to(targets, {
            opacity: 1,
            y: 0,
            duration: 0.7,
            stagger: { each: 0.11, from: "start" },
            ease: "back.out(1.2)",
            clearProps: "opacity,transform"
          })
          growLines(root, 0.3)
        }
      })
    })

    if (selves.length > 0) {
      gsap.set(selves, { opacity: 0, y: 40 })
      ScrollTrigger.batch(selves, {
        start: START,
        once: true,
        onEnter: (batch) => {
          gsap.to(batch, {
            opacity: 1,
            y: 0,
            duration: 0.6,
            stagger: 0.1,
            ease: "power2.out",
            // a transform left on a block would move the fixed elements and maps inside it
            clearProps: "opacity,transform"
          })
          batch.forEach(block => growLines(block, 0.35))
        }
      })
    }

  }, document.body)
}

function growLines (root, delay) {
  const lines = root.querySelectorAll("[data-gsap-reveal-line]")
  if (lines.length === 0) return
  gsap.to(lines, { scaleX: 1, duration: 0.7, delay, stagger: 0.15, ease: "expo.out", clearProps: "transform" })
}

function resolveTargets (root) {
  const marked = root.querySelectorAll("[data-gsap-reveal-item]")
  if (marked.length > 0) {
    return gsap.utils.toArray(marked)
  }
  return gsap.utils.toArray(root.querySelectorAll(":scope > *"))
}
