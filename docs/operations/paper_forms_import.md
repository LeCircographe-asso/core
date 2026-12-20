# Import des fiches d'adhésion papier

> **Statut** : internal (reprise unique)
> **Code** : `app/services/intake/`, `lib/tasks/intake.rake`

Les fiches scannées sont lues par une IA installée sur l'ordinateur (Ollama), puis préparées au format du tableur
des adhérents Cirque. L'import lui-même est celui de l'admin (`/admin/imports`). Ces commandes n'écrivent rien en
base, et les fichiers restent hors du dépôt, dans `~/intake-data` (ou `INTAKE_DIR`).

| Étape | Commande | Résultat |
|---|---|---|
| 1. Préparer | exporter le tableur en CSV | `~/intake-data/adherents.csv`, et les scans (PDF, PNG ou JPEG) dans `scans/` |
| 2. Lire | `LIMIT=10 bin/rails "intake:extract[~/intake-data/scans]"`, puis sans `LIMIT` | `intake.csv`, une ligne par image ou par page de PDF (une fiche par page) ; relancer reprend là où ça s'est arrêté |
| 3. Relire | `bin/rails intake:review` | page `http://localhost:4747` : le scan à côté des champs, les fiches douteuses d'abord |
| 4. Produire | bouton « Créer le fichier à importer », ou `bin/rails intake:export` | `a_importer.csv` : les fiches prêtes qui manquent au tableur |
| 5. Importer | `/admin/imports` | rapport ligne à ligne, conflits à arbitrer |

La page de relecture ne tourne que sur l'ordinateur, le temps de la commande ; elle ne fait pas partie du site. Chaque
enregistrement refait le contrôle de toutes les fiches. « Mettre de côté » écarte une page vide, un doublon ou une
adhésion Basique (`reviewed` = `non`). Sans la page : `bin/rails intake:check`, corriger `intake.csv` dans un tableur,
mettre `1` dans `reviewed`, puis `intake:export`. Une ligne `error` n'est jamais exportée, même relue.

Réglages : `INTAKE_DIR`, `INTAKE_YEAR` (2026), `INTAKE_MODEL` (`qwen2.5vl:7b`).

## Nom des PDF

Un PDF nommé d'après ses numéros (`scan 325 à 374.pdf`) sert au contrôle : un numéro lu hors de cette plage, illisible
ou en double est signalé, avec celui attendu d'après la place de la page. Ne mettre dans `scans` que des fiches
d'adhésion, pas la comptabilité.

## Règles

- `status` : `ok`, `warn` (à vérifier), `error` (l'import refuserait la ligne), `known` (déjà dans le tableur, jamais
  reprise). `325` devient `26C325`.
- Une fiche écrite entièrement à la main est toujours en `warn` : sans intitulés, le modèle peut inverser le nom et le
  prénom ou se tromper de date. Une personne la relit en entier.
- Rien n'est deviné : sans mode de paiement, écrire `Inconnu` si personne ne le sait.
- `payment_amount` doit être la part de l'adhésion : l'import enregistre ce montant comme paiement de l'adhésion.
- Les adhésions Basiques (`26U…`) ne sont pas exportées, l'import en ferait des adhésions Cirque. `pass_product` et
  `tickets_used` restent dans `intake.csv` : le format du tableur n'a pas de colonne pour les cotisations.
