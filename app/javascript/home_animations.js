import { prefersReducedMotion } from "lib/gsap/animation_prefs"
import { gsap, gsapScoped } from "lib/gsap/register"

document.addEventListener("turbo:load", animateHero)

/**
 * A wave runs through the title, then through the intro and the buttons.
 * Everything is visible from the first paint and only moves from its resting place and back:
 * never hide these blocks (opacity) while waiting for this file. On a phone the text would show up
 * seconds later, or blink if it was already painted.
 */
function animateHero () {
  const title = document.querySelector(".home-hero-title")
  if (!title || prefersReducedMotion()) return

  const scope = title.closest("[data-home-animations-scope]")
  const followers = gsap.utils.toArray(scope.querySelectorAll(".hero-intro, .main-button"))

  gsapScoped(() => {
    const { letters, restore } = splitIntoLetters(title)

    gsap.timeline({ defaults: { ease: "none" } })
      .to(letters, {
        keyframes: { yPercent: [0, -16, 0], easeEach: "sine.inOut" },
        duration: 0.6,
        stagger: 0.06,
        onComplete: restore
      })
      .to(followers, {
        keyframes: { y: [0, -8, 0], easeEach: "sine.inOut" },
        duration: 0.6,
        stagger: 0.12,
        onComplete: () => gsap.set(followers, { clearProps: "transform" })
      }, "-=0.45")

    return restore
  }, scope)
}

/**
 * Splits each word of the title into one span per letter. `restore` puts the original title back:
 * once the wave is over, and before Turbo caches the page.
 * The label keeps screen readers from spelling the title while it is split.
 */
function splitIntoLetters (title) {
  const words = [...title.querySelectorAll(".home-hero-title-word")]
  const texts = words.map((word) => word.textContent)

  title.setAttribute("aria-label", texts.join(" "))
  const letters = words.flatMap((word, index) => {
    const spans = [...texts[index]].map((char) => {
      const span = document.createElement("span")
      span.textContent = char
      span.style.display = "inline-block"
      span.setAttribute("aria-hidden", "true")
      return span
    })
    word.style.whiteSpace = "nowrap"
    word.replaceChildren(...spans)
    return spans
  })

  const restore = () => {
    title.removeAttribute("aria-label")
    words.forEach((word, index) => {
      word.removeAttribute("style")
      word.textContent = texts[index]
    })
  }

  return { letters, restore }
}
