// Le peu de JS dont les modales <dialog class="modal"> ont encore besoin (le style et le
// reste sont dans app/assets/tailwind/components/modal.css) :
//
// - ouvrir : n'importe quel élément portant data-modal-open="id-de-la-dialog" l'ouvre au clic,
//   sans contrôleur dédié ;
// - fermer au clic sur le fond : le navigateur ne le fait pas partout tout seul ;
// - fermer avant que Turbo ne garde la page en cache : sinon le bouton Retour la ferait
//   réapparaître ouverte, figée.
//
// Fermer depuis l'intérieur ne demande pas de JS : un <button> dans un <form method="dialog">,
// ou un bouton de formulaire avec formmethod="dialog", ferme la modale tout seul.

document.addEventListener("click", (event) => {
  const trigger = event.target.closest?.("[data-modal-open]")
  if (!trigger) return

  const dialog = document.getElementById(trigger.dataset.modalOpen)
  if (!(dialog instanceof HTMLDialogElement) || dialog.open) return

  event.preventDefault()
  dialog.showModal()
})

// Un clic sur le fond a pour cible la <dialog> elle-même (son panneau la remplit entièrement).
// On exige que le clic ait aussi COMMENCÉ sur le fond : une sélection de texte commencée dans
// la modale et relâchée dehors ne doit pas la fermer.
let pressedOnBackdrop = null

document.addEventListener("pointerdown", (event) => {
  pressedOnBackdrop = event.target instanceof HTMLDialogElement ? event.target : null
})

document.addEventListener("click", (event) => {
  const dialog = event.target
  if (!(dialog instanceof HTMLDialogElement) || !dialog.matches(".modal[open]")) return
  if (pressedOnBackdrop !== dialog) return

  dialog.close()
})

document.addEventListener("turbo:before-cache", () => {
  document.querySelectorAll("dialog.modal[open]").forEach((dialog) => dialog.close())
})
