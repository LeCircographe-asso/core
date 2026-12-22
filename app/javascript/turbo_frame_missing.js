// Réponse sans le cadre attendu (page d'erreur, jeton de sécurité expiré, page de connexion, lien qui
// mène ailleurs…) : Turbo écrirait « Content missing » dans le cadre. On affiche la page reçue en entier.
document.addEventListener("turbo:frame-missing", (event) => {
  const { response, visit } = event.detail
  event.preventDefault()
  visit(response)
})
