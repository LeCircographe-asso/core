// No page is cached: a cached page goes stale at the next deploy (it points to CSS/JS
// digests that no longer exist, so it renders half broken) and admin pages carry members'
// personal data that must not stay in the browser. Offline, navigations get the small
// self-contained page below instead. Bumping CACHE_NAME makes "activate" delete the page
// copies left by earlier versions on every device.
const CACHE_NAME = "circographe-v2"

const OFFLINE_HTML = `<!doctype html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="turbo-visit-control" content="reload">
<title>Hors ligne · Le Circographe</title>
<style>
  body { margin: 0; min-height: 100vh; display: grid; place-items: center; background: #f6f4ef;
         font-family: system-ui, -apple-system, "Segoe UI", sans-serif; color: #1f2937; }
  main { max-width: 26rem; padding: 2rem; text-align: center; }
  h1 { font-size: 1.4rem; margin: 0 0 .75rem; color: #1F5C55; }
  p { line-height: 1.5; margin: 0 0 1.5rem; }
  button { font: inherit; font-weight: 600; color: #fff; background: #1F5C55; border: 0;
           border-radius: 999px; padding: .75rem 1.5rem; min-height: 44px; cursor: pointer; }
</style>
</head>
<body>
<main>
  <h1>Tu es hors ligne</h1>
  <p>Le Circographe n'est pas joignable pour le moment. Vérifie ta connexion, puis réessaie.</p>
  <button type="button" onclick="location.reload()">Réessayer</button>
</main>
</body>
</html>`

// Install: skip waiting to activate immediately
self.addEventListener("install", () => {
  self.skipWaiting()
})

// Activate: delete every earlier cache (page copies of v1), then control open pages
self.addEventListener("activate", (event) => {
  event.waitUntil(
    caches.keys()
      .then((names) =>
        Promise.all(
          names
            .filter((n) => n.startsWith("circographe-") && n !== CACHE_NAME)
            .map((n) => caches.delete(n))
        )
      )
      .then(() => self.clients.claim())
  )
})

// A page request: a browser navigation, or a Turbo Drive visit (a same-origin GET fetch
// asking for HTML, not a "navigate" request), which is how most in-app links load.
function isPageRequest (request) {
  if (request.mode === "navigate") return true
  if (request.method !== "GET" || new URL(request.url).origin !== self.location.origin) return false
  return (request.headers.get("Accept") || "").includes("text/html")
}

// Fetch: page requests always go to the network; offline, the page above. On a Turbo visit
// its turbo-visit-control meta makes Turbo reload as a real navigation, so the page is its
// own document (inline style and button allowed) instead of being merged into the app's
// page under the app's CSP. Everything else (assets, JSON, Turbo Streams) is left to the
// browser and its HTTP cache. A fetch handler is also what Chrome needs to offer installing.
self.addEventListener("fetch", (event) => {
  if (!isPageRequest(event.request)) return

  // 200 for a Turbo visit: Turbo renders 4xx/5xx with its error renderer, which ignores
  // turbo-visit-control; a 200 makes it honour the meta and reload. A real navigation keeps 503.
  const status = event.request.mode === "navigate" ? 503 : 200
  event.respondWith(
    fetch(event.request).catch(() =>
      new Response(OFFLINE_HTML, {
        status,
        headers: { "Content-Type": "text/html; charset=utf-8", "Cache-Control": "no-store" }
      })
    )
  )
})

// Push: the JSON sent by app/jobs/push_notification_job.rb. A notification is shown whatever happens,
// even for an unreadable message: Safari cuts the subscription of a site that receives a push in silence.
self.addEventListener("push", (event) => {
  event.waitUntil(showPush(event.data))
})

function showPush (data) {
  let notification = {}
  try {
    notification = data.json().notification || {}
  } catch {
    // Not JSON: the default text below.
  }
  const { title = "Le Circographe", body = "Tu as une nouvelle notification.", lang = "fr", navigate = "/" } = notification
  return self.registration.showNotification(title, { body, lang, icon: "/icon.png", data: { navigate } })
}

// Tap: the page of the notification, in a window of the app that is already open if there is one.
self.addEventListener("notificationclick", (event) => {
  event.notification.close()
  event.waitUntil(openPage(event.notification.data?.navigate || "/"))
})

async function openPage (address) {
  // Same site only, whatever the message says.
  const asked = new URL(address, self.location.origin)
  const url = asked.origin === self.location.origin ? asked.href : self.location.origin

  const [open] = await self.clients.matchAll({ type: "window" })
  if (!open) return self.clients.openWindow(url)

  await open.focus()
  return open.navigate(url)
}
