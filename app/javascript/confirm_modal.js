import { Turbo } from "@hotwired/turbo-rails"

// Confirmation des actions, dans la <dialog id="confirm-modal"> de shared/_confirm_modal.
// Le navigateur gère Échap, le focus et le fond ; modal_dialogs.js gère le clic sur le fond
// et la fermeture avant le cache Turbo. Ici : remplir le texte, ouvrir, et lire la réponse.

const DEFAULT_CONFIRM_MESSAGE = "Es-tu sûr·e de vouloir continuer ?"
const DEFAULT_CONFIRM_BODY_FALLBACK = "Êtes-vous sûr de vouloir poursuivre cette action ?"
const DEFAULT_CONFIRM_TITLE = "Confirmation"

const DELETE_FORM_SELECTOR = "form"

function modal() {
  return document.getElementById("confirm-modal")
}

// Default texts come from the modal's data attributes (translated by shared/_confirm_modal via
// config/locales); the French constants above are only a fallback when they are missing.
function label(name, fallback) {
  return modal()?.dataset?.[name] || fallback
}

function paragraph(text, className = "text-base leading-relaxed") {
  const p = document.createElement("p")
  p.className = className
  p.textContent = text
  return p
}

// Fills the modal, opens it, and resolves to true only when "confirm" was pressed. Escape,
// "cancel", a click on the backdrop or Turbo caching the page all close it with another value.
function ask({ title, confirmText, cancelText, content }) {
  const dialog = modal()
  if (!(dialog instanceof HTMLDialogElement)) return null

  document.getElementById("confirm-modal-title").textContent =
    title ?? label("defaultTitle", DEFAULT_CONFIRM_TITLE)
  document.getElementById("confirm-modal-confirm").textContent =
    confirmText ?? label("confirmText", "Confirmer")
  document.getElementById("confirm-modal-cancel").textContent =
    cancelText ?? label("cancelText", "Annuler")
  document.getElementById("confirm-modal-message").replaceChildren(...content)

  return new Promise((resolve) => {
    dialog.returnValue = ""
    dialog.addEventListener("close", () => resolve(dialog.returnValue === "confirm"), { once: true })
    dialog.showModal()
  })
}

function showModal(message) {
  const text = message || label("defaultMessage", DEFAULT_CONFIRM_MESSAGE)
  return ask({ content: [paragraph(text)] }) ?? Promise.resolve(window.confirm(text))
}

export function openRichConfirmModal(options = {}) {
  const { introText = "", htmlBody = "" } = options
  const content = []

  if (introText) content.push(paragraph(introText, "text-base leading-relaxed text-gray-700"))
  if (htmlBody) {
    const wrap = document.createElement("div")
    wrap.className =
      "mt-2 max-h-52 overflow-y-auto rounded-lg bg-gray-50 px-3 py-2 text-sm text-gray-900 border border-gray-100"
    wrap.innerHTML = htmlBody
    content.push(wrap)
  }
  if (content.length === 0) {
    content.push(paragraph(label("defaultBody", DEFAULT_CONFIRM_BODY_FALLBACK)))
  }

  return (
    ask({ ...options, content }) ??
    Promise.resolve(window.confirm(introText || DEFAULT_CONFIRM_MESSAGE))
  )
}

function isDeleteForm(form) {
  if (!(form instanceof HTMLFormElement)) return false
  if (form.dataset.confirmIgnore === "true") return false

  if (form.dataset.turboConfirm) return true

  const method = (form.getAttribute("method") || "").toLowerCase()
  if (method === "delete") return true

  const hiddenMethod = form.querySelector("input[name='_method'][value='delete']")
  if (hiddenMethod) return true

  const submitter = form.querySelector("[data-method='delete']")
  if (submitter) return true

  return false
}

function applyDefaultConfirmMessages(root = document) {
  if (!root) return

  const forms = []

  if (root instanceof HTMLFormElement) {
    forms.push(root)
  } else if (root.querySelectorAll) {
    forms.push(...root.querySelectorAll(DELETE_FORM_SELECTOR))
    if (root.matches && root.matches(DELETE_FORM_SELECTOR)) {
      forms.push(root)
    }
  }

  forms.forEach((form) => {
    if (form.dataset.confirmInitialized === "true") return

    if (isDeleteForm(form)) {
      const submitter = form.querySelector("[data-turbo-confirm]")

      if (!form.dataset.turboConfirm && submitter?.dataset.turboConfirm) {
        form.dataset.turboConfirm = submitter.dataset.turboConfirm
      }

      if (!form.dataset.turboConfirm) {
        form.dataset.turboConfirm = label("defaultMessage", DEFAULT_CONFIRM_MESSAGE)
      }
    }

    form.dataset.confirmInitialized = "true"
  })
}

document.addEventListener("turbo:load", () => {
  applyDefaultConfirmMessages()

  if (!window.__confirmModalObserver) {
    window.__confirmModalObserver = new MutationObserver((mutations) => {
      mutations.forEach((mutation) => {
        mutation.addedNodes.forEach((node) => {
          if (node.nodeType !== Node.ELEMENT_NODE) return

          if (node.matches && node.matches(DELETE_FORM_SELECTOR)) {
            delete node.dataset.confirmInitialized
            applyDefaultConfirmMessages(node)
          } else if (node.querySelectorAll) {
            applyDefaultConfirmMessages(node)
          }
        })
      })
    })

    window.__confirmModalObserver.observe(document.body, {
      childList: true,
      subtree: true
    })
  }
})

Turbo.config.forms.confirm = (message) => showModal(message)
