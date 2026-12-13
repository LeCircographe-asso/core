import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = {
    lat: Number,
    lng: Number,
    name: String,
    address: String,
    zoom: { type: Number, default: 17 }
  }

  async connect () {
    this._disconnected = false
    this._lastSize = { w: 0, h: 0 }
    this._resizeFrame = null
    this.L = await this._loadLeaflet()

    if (this._disconnected || !this.element.isConnected) return

    // Attendre 2 frames : la grille / le turbo-frame ont souvent une hauteur encore à 0 au premier paint.
    requestAnimationFrame(() => {
      requestAnimationFrame(() => {
        if (this._disconnected || !this.element.isConnected) return
        this._initMap()
      })
    })
  }

  _initMap () {
    if (this._disconnected || !this.element.isConnected) return

    this._resizeTimeouts = []

    const scheduleInvalidate = (force = false) => {
      if (!this.map) return
      if (this._resizeFrame != null) cancelAnimationFrame(this._resizeFrame)
      this._resizeFrame = requestAnimationFrame(() => {
        this._resizeFrame = null
        const el = this.element
        const w = el.clientWidth
        const h = el.clientHeight
        if (w <= 0 || h <= 0) return
        if (!force && w === this._lastSize.w && h === this._lastSize.h) return
        this._lastSize = { w, h }
        this.map.invalidateSize({ animate: false })
      })
    }

    this.boundTurboFrameLoad = (e) => {
      if (e.target.contains(this.element)) scheduleInvalidate(true)
    }
    document.addEventListener("turbo:frame-load", this.boundTurboFrameLoad)

    this.boundWindowResize = () => scheduleInvalidate(true)
    window.addEventListener("resize", this.boundWindowResize)

    // Au doigt, la carte ne se déplace qu'à deux doigts : avec un seul, elle bloquait le défilement de la page.
    const dragging = !window.matchMedia("(pointer: coarse)").matches
    this.map = this.L.map(this.element, { dragging }).setView([this.latValue, this.lngValue], this.zoomValue)

    // Tuiles OpenStreetMap ; rendu 100 % Leaflet côté navigateur (pas d’iframe ni SDK tiers).
    // CARTO (cartocdn.com) exige désormais une clé : ses tuiles ne montraient plus que
    // « API KEY REQUIRED ». Usage modéré (une carte, un point) conforme à la politique
    // d'usage des tuiles OSM ; l'attribution est obligatoire (licence ODbL).
    this.L.tileLayer("https://tile.openstreetmap.org/{z}/{x}/{y}.png", {
      attribution:
        '&copy; <a href="https://www.openstreetmap.org/copyright" rel="nofollow noopener">contributeurs d’OpenStreetMap</a>',
      maxZoom: 19
    }).addTo(this.map)

    // Pas d’images CDN (évite icône cassée si cdnjs / tracking bloqués) — cercle aux couleurs du site.
    this.L.circleMarker([this.latValue, this.lngValue], {
      radius: 10,
      color: "#1F5C55",
      fillColor: "#5836A5",
      fillOpacity: 0.9,
      weight: 3
    }).addTo(this.map).bindPopup(this.#popupContent())

    this.map.whenReady(() => {
      scheduleInvalidate(true)
      ;[120, 350, 700].forEach(ms => {
        const id = setTimeout(() => scheduleInvalidate(true), ms)
        this._resizeTimeouts.push(id)
      })
    })

    this.resizeObserver = new ResizeObserver(() => scheduleInvalidate(false))
    this.resizeObserver.observe(this.element)
  }

  disconnect () {
    this._disconnected = true
    this._resizeTimeouts?.forEach(id => clearTimeout(id))
    this._resizeTimeouts = null
    if (this.boundTurboFrameLoad) {
      document.removeEventListener("turbo:frame-load", this.boundTurboFrameLoad)
      this.boundTurboFrameLoad = null
    }
    if (this.boundWindowResize) {
      window.removeEventListener("resize", this.boundWindowResize)
      this.boundWindowResize = null
    }
    if (this._resizeFrame != null) cancelAnimationFrame(this._resizeFrame)
    this._resizeFrame = null
    this.resizeObserver?.disconnect()
    this.resizeObserver = null
    this.map?.remove()
    this.map = null
  }

  async _loadLeaflet () {
    if (this.constructor.leafletModule) return this.constructor.leafletModule

    const module = await import("leaflet")
    this.constructor.leafletModule = module
    return module
  }

  // Name and address of the place (config/association.yml), as text nodes: never parsed as HTML.
  #popupContent () {
    const popup = document.createElement("div")
    const name = document.createElement("strong")
    name.textContent = this.nameValue
    popup.append(name, document.createElement("br"), this.addressValue)
    return popup
  }
}
