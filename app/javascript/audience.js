// Compte une page dans Umami, seulement si le serveur l'a marquée publique (meta « audience-page »,
// ApplicationController#audience_page?). Le suivi automatique d'Umami reste coupé : il s'accroche à
// l'historique, donc Turbo lui ferait suivre aussi le backoffice et les liens à code secret.
// On n'envoie ni paramètres d'adresse ni page précédente du site, seulement le site d'origine.
let lastPath = null
let referrerSent = false

function externalReferrer() {
  if (referrerSent || !document.referrer) return ""
  const { origin } = new URL(document.referrer)
  return origin === location.origin ? "" : origin
}

function countPage() {
  const script = document.querySelector("script[data-website-id]")
  if (!script || !document.querySelector('meta[name="audience-page"]')) {
    lastPath = null
    return
  }
  if (!window.umami) {
    script.addEventListener("load", countPage, { once: true })
    return
  }
  if (location.pathname === lastPath) return

  lastPath = location.pathname
  const referrer = externalReferrer()
  referrerSent = true
  window.umami.track((page) => ({ ...page, url: location.pathname, referrer }))
}

// Clics importants : data-audience-event="…" sur un lien ou un bouton, avec un nom de Umami::EVENTS.
function countClick(event) {
  const name = event.target.closest?.("[data-audience-event]")?.dataset.audienceEvent
  if (!name || !window.umami || !document.querySelector('meta[name="audience-page"]')) return

  window.umami.track((page) => ({ ...page, name, url: location.pathname, referrer: "" }))
}

document.addEventListener("turbo:load", countPage)
document.addEventListener("click", countClick, { capture: true })
