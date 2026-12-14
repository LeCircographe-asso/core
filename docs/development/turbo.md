# Turbo et Importmap

> **Statut** : stable
> **Public cible** : contributeur
> **Dernière vérification** : 2026-12-03
> **Sources de vérité** : `config/importmap.rb`, `app/javascript/controllers/`, `app/views/`.

Règle : Turbo d'abord, Stimulus ensuite (voir [`../design/color_system.md`](../design/color_system.md)).

## Exemples dans le code

- **Frame** chargée à la demande : `events_upcoming` (`home/index`, `EventsController#upcoming`).
- **Mise à jour en direct** : `admin/import_runs/show` (`broadcasts_refreshes` + `turbo_refreshes_with method: :morph`).
- **Confirmation** : `data-turbo-confirm` (affichée par `confirm_modal.js`). Un formulaire `DELETE` la demande toujours, sauf avec `data-confirm-ignore="true"` (déconnexion, bannière).
- **Message (flash) en Turbo Stream** : `turbo_stream.update("flash", partial: "shared/flash")`, jamais `replace` (le message suivant n'aurait plus de place). `flash[:info]` reste affiché jusqu'à ce qu'on le ferme.

## Règles

- La réponse à une frame contient le même `id`. Prévoir aussi la page complète quand `turbo_frame_request?` est faux.
- Un cadre dont les liens ouvrent d'autres pages (cartes chargées à la demande, carte d'événement admin) porte `target="_top"`. Seuls les liens qui doivent rester dans le cadre portent `data-turbo-frame` avec son `id`.
- Filet de sécurité (`turbo_frame_missing.js`) : si une réponse n'a pas le cadre attendu (erreur 500, jeton CSRF expiré, page de connexion), la page reçue s'affiche en entier au lieu de « Content missing ». Ce filet n'est pas une raison d'oublier la règle ci-dessus.
- Limiter chaque flux à son public (`turbo_stream_from [:events, current_user.id]`) pour ne pas montrer des données au mauvais rôle.
- Retirer dans `disconnect()` tout écouteur posé dans `connect()`. `bind(this)` crée une nouvelle fonction : la garder dans une variable, ou utiliser `data-action`.
- Importmap : `bin/importmap pin nom` / `unpin nom`, puis importer exactement ce nom.

## Pannes courantes

| Message | Cause | Solution |
| --- | --- | --- |
| `Failed to register controller … bare specifier` | Bibliothèque absente d'importmap | `bin/importmap pin …` |
| `response (200) did not contain the expected <turbo-frame>` (la page entière s'affiche alors) | `id` de frame absent | Ajouter la frame, ou `data-turbo-frame="_top"` |
| `NetworkError` pendant une visite | Route, erreur 500 ou CSP | Onglet Réseau, puis `log/development.log` |
| Barre de chargement sans fin | Requête de frame bloquée | Onglet Réseau, filtre Fetch |
