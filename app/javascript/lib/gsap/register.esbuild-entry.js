/**
 * Entrée esbuild uniquement — regénérer : bundle exec rake gsap:bootstrap
 * Ne pas importer ce fichier depuis l’app ; utiliser importmap → gsap-bootstrap.js
 */
import gsap from "../../../../vendor/javascript/gsap/index.js"
import ScrollTrigger from "../../../../vendor/javascript/gsap/ScrollTrigger.js"
import Flip from "../../../../vendor/javascript/gsap/Flip.js"
import Draggable from "../../../../vendor/javascript/gsap/Draggable.js"
import Observer from "../../../../vendor/javascript/gsap/Observer.js"

// Only the plugins the app uses: each one weighs on every page.
//   ScrollTrigger → public_animations.js   Draggable → carousel, sortable   Flip → sortable
//   Observer → lightbox (swipe); it ships inside ScrollTrigger anyway, so it costs nothing
// To add one, import and register it here, then rebuild (bundle exec rake gsap:bootstrap).
gsap.registerPlugin(ScrollTrigger, Flip, Draggable, Observer)

const trackedContexts = []

export function trackGsapContext (ctx) {
  trackedContexts.push(ctx)
  return ctx
}

export function gsapScoped (setup, scope) {
  const ctx = gsap.context(setup, scope)
  trackedContexts.push(ctx)
  return ctx
}

function revertTrackedContexts () {
  while (trackedContexts.length) {
    trackedContexts.pop().revert()
  }
}

function cleanupBeforeTurboCache () {
  revertTrackedContexts()

  ScrollTrigger.getAll().forEach((st) => st.kill())
  ScrollTrigger.clearScrollMemory()

  gsap.globalTimeline.clear()
}

let lifecycleInstalled = false

export function installGsapTurboLifecycle () {
  if (lifecycleInstalled) return
  lifecycleInstalled = true
  document.addEventListener("turbo:before-cache", cleanupBeforeTurboCache)
}

installGsapTurboLifecycle()

export { gsap, ScrollTrigger, Flip, Draggable, Observer }
