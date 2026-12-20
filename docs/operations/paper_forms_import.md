# Import des fiches d'adhésion papier

> **Statut** : internal (import unique)
> **Code** : `app/services/intake/`, `lib/tasks/intake.rake`

Les fiches scannées sont lues par une IA installée sur l'ordinateur (Ollama). Rien n'est envoyé ailleurs, et les
fichiers restent hors du dépôt, dans `~/intake-data` (ou `INTAKE_DIR`).

| Étape | Commande | Résultat |
|---|---|---|
| 1. Lire | `LIMIT=10 bin/rails "intake:extract[~/intake-data/scans]"`, puis sans `LIMIT` | `intake.csv`, une ligne par image PNG ou JPEG ; relancer reprend là où ça s'est arrêté |
| 2. Contrôler | `bin/rails intake:check` | remplit `status` (`ok`, `warn`, `error`) et `issues` ; affiche les numéros sans fiche |
| 3. Relire | dans un tableur | corriger, puis mettre `1` dans `reviewed` ; relancer l'étape 2 autant de fois que voulu |
| 4. Essayer | `DRY_RUN=1 bin/rails intake:import` | fait tout puis annule ; détail dans `intake_report.csv` |
| 5. Importer | `bin/rails intake:import` | les lignes `ok` ou relues ; relancer ne crée pas de doublon |

Réglages : `INTAKE_DIR`, `INTAKE_YEAR` (2026), `INTAKE_MODEL` (`qwen2.5vl:7b`).

## Règles

- `325` devient `26C325`, `26U012` reste tel quel. Mêmes règles que l'import du tableur (personne déjà connue,
  renouvellement, historique des numéros). Un conflit reste refusé même relu : il se règle sur la fiche.
- **Aucun paiement n'est créé** : la fiche ne dit pas comment c'était payé. Ces adhésions apparaissent comme
  « sans paiement » jusqu'à la deuxième passe (comptabilité).
- `pass_product` devient une cotisation (`Contribution`). `tickets_used` : un élément par séance, séparé par `|`,
  sa date complète ou `x`. Toutes comptent dans les séances utilisées ; seules les datées créent une présence.
- `legacy_number`, `import_source` et `imported_at` gardent l'origine sur `memberships`, `contributions` et `attendances`.
- Le contrôle compare avec la base où il est lancé : le refaire sur la base de destination avant d'y importer.
