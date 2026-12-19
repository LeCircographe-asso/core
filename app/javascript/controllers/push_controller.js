import { Controller } from "@hotwired/stimulus"

// Turns notifications on for this device (docs/development/push_notifications.md). JS is needed here:
// only the browser can ask the permission and give the device's push address. Everything else is
// plain Rails: the address is written in a hidden form, which is then submitted.
export default class extends Controller {
  static targets = ["panel", "form", "endpoint", "p256dh", "auth", "enableButton", "pending", "error"]
  static values = { publicKey: String, subscribed: Boolean }

  async connect() {
    this.show(this.state())
    if (!this.supported()) return

    // Ready before the tap: Safari only accepts subscribe() straight from the user's gesture.
    this.registration = await navigator.serviceWorker.ready
    if (this.hasEnableButtonTarget) this.enableButtonTarget.disabled = false
  }

  async enable() {
    this.errorTarget.hidden = true
    this.enableButtonTarget.disabled = true
    // About a second, but up to half a minute in a browser that never used notifications (measured in Chrome).
    this.pendingTarget.hidden = false
    try {
      const { endpoint, keys } = (await this.subscribe()).toJSON()
      this.endpointTarget.value = endpoint
      this.p256dhTarget.value = keys.p256dh
      this.authTarget.value = keys.auth
      this.formTarget.requestSubmit()
    } catch (error) {
      this.pendingTarget.hidden = true
      this.enableButtonTarget.disabled = false
      if (Notification.permission === "denied") return this.show("denied")

      // Question closed without an answer: nothing to report, the button stays.
      if (error.name === "NotAllowedError") return
      console.warn("Push subscription failed:", error)
      this.errorTarget.hidden = false
    }
  }

  // Also asks the permission. userVisibleOnly: every message shows a notification (required).
  async subscribe() {
    const options = { userVisibleOnly: true, applicationServerKey: this.keyBytes() }
    try {
      return await this.registration.pushManager.subscribe(options)
    } catch (error) {
      if (error.name !== "InvalidStateError") throw error

      // Subscribed with a former server key: drop that subscription, then start again.
      const former = await this.registration.pushManager.getSubscription()
      await former?.unsubscribe()
      return this.registration.pushManager.subscribe(options)
    }
  }

  state() {
    if (!this.supported()) return this.isIos() && !this.isInstalled() ? "install" : "unsupported"
    if (Notification.permission === "denied") return "denied"

    return this.subscribedValue && Notification.permission === "granted" ? "on" : "off"
  }

  show(state) {
    this.panelTargets.forEach((panel) => { panel.hidden = panel.dataset.state !== state })
  }

  // On iPhone these only exist in the app opened from the home screen, not in a Safari tab.
  supported() {
    return "serviceWorker" in navigator && "PushManager" in window && "Notification" in window
  }

  isInstalled() {
    return window.matchMedia("(display-mode: standalone)").matches || navigator.standalone === true
  }

  // An iPad says it is a Mac, but a Mac has no touch screen.
  isIos() {
    return /iPad|iPhone|iPod/.test(navigator.userAgent) ||
      (navigator.userAgent.includes("Macintosh") && navigator.maxTouchPoints > 1)
  }

  // The key is text (URL-safe base64); Safari before 18 wants bytes.
  keyBytes() {
    const base64 = this.publicKeyValue.replace(/-/g, "+").replace(/_/g, "/")
    return Uint8Array.from(atob(base64), (char) => char.charCodeAt(0))
  }
}
