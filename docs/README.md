# Documentation — Le Circographe

> **Statut** : stable
> **Public cible** : contributeur, équipe
> **Dernière vérification** : 2026-12-11 (tri : 5 documents clos supprimés, sauvegardes rangées dans `operations/`)
> **Sources de vérité** : structure réelle du dossier `docs/`.

Index de la documentation Markdown du projet. Pour le démarrage et le déploiement, voir le [`README.md`](../README.md) à la racine.

## Cartographie

```
docs/
  README.md             ← (ici) index, gouvernance, statuts
  glossary.md           lexique canonique
  domain_model.md       modèle de domaine
  payments.md           paiements, lignes, dons

  domain/               règles métier
  architecture/         modèles, services, contrôleurs
  development/          tests, Turbo, assets
  design/               design system stable
  operations/           déploiement, sauvegardes, logs (source de vérité ops)
  mailers/              envoi des emails

  legacy/               snapshots historiques non normatifs

  internal/             ← versionné, mais réservé équipe
                          (TODO, backlogs, audits datés, plans en cours)
  _drafts/              ← gitignored (brouillons Cursor / audits ponctuels)
```

---

## Gouvernance documentaire

### Statuts

Chaque document Markdown déclare un statut dans son header :

| Statut | Sens |
| --- | --- |
| `stable` | Vérifiée contre le code, vocabulaire canonique, prête pour `dev`. |
| `draft` | En cours d'écriture, ne doit pas être mergée dans `dev`. |
| `internal` | Utile équipe, non publique. Range dans `docs/internal/`. |
| `legacy` | Historique non normatif. Range dans `docs/legacy/`. |
| `deprecated` | Marquée pour suppression au prochain cycle. |

Un document dont le sujet est clos (migration faite, plan exécuté) est **supprimé**, pas archivé : l'historique git le garde. `legacy/` ne garde que ce qui sert encore à une étape à venir.

### Règles (résumé)

1. Toute doc publique a une **source de vérité code** (`app/`, `db/`, `config/`, `spec/`, `.github/`).
2. Toute doc métier utilise le **vocabulaire canonique** (voir [`glossary.md`](glossary.md)).
3. Les **TODO, backlogs, audits ponctuels** vont dans `docs/internal/` (versionné, équipe) ou `docs/_drafts/` (gitignored).
4. Toute doc **legacy** est isolée dans `docs/legacy/` avec encadré « non normatif ».
5. Toute **divergence code/doc** ouvre une issue ou une question — jamais d'auto-correction silencieuse.
6. Toute **suppression** est justifiée dans le commit message.

### Template de header

```markdown
# Titre du document

> **Statut** : stable | draft | internal | legacy | deprecated
> **Public cible** : contributeur | équipe dev | équipe ops | métier
> **Dernière vérification** : YYYY-MM-DD
> **Sources de vérité** :
> - `app/models/example.rb`
> - `db/schema.rb` (table `examples`)
>
> **À vérifier** :
> - [ ] Encore à jour après PR #123 ?
```

## Domaine et vocabulaire

- [`glossary.md`](glossary.md) — lexique canonique FR/EN, termes interdits.
- [`domain_model.md`](domain_model.md) — diagramme Mermaid + responsabilités des agrégats (invariant `User` → `Person`).
- [`payments.md`](payments.md) — `Payment`, `PaymentLine`, `Donation` et la dette legacy `item_type:"Payment"`.
- [`domain/business_logic.md`](domain/business_logic.md) — règles métier complètes (adhésion, cotisation, paiements).
- [`domain/happy_path_flows.md`](domain/happy_path_flows.md) — flux nominaux : Register, Link, Membership, Contribution, Donation.
- [`domain/data_integrity_rules.md`](domain/data_integrity_rules.md) — checklist des invariants + requêtes d'intégrité.
- [`domain/role_permissions.md`](domain/role_permissions.md) — matrice rôles/permissions + feature flags.

## Architecture

- [`architecture/overview.md`](architecture/overview.md) — Person/User, RGPD, ViewComponents ; conventions des contrôleurs.
- [`architecture/services.md`](architecture/services.md) — catalogue des services `People::*`.
- [`architecture/models.md`](architecture/models.md) — modèles, concerns, zones de stabilité, dettes techniques.

## Tests

- [`development/testing.md`](development/testing.md) — guide TDD unifié (philosophie, setup, couverture, gaps, CI).
- [`development/docker_local.md`](development/docker_local.md) — lancer en local l'image exacte du staging ou de la prod (`bin/docker-local`), avec mails, sauvegardes et analytics coupés.

## Frontend, UX et design

- [`development/frontend.md`](development/frontend.md) — natif d'abord (HTML/CSS, ce qui reste en JS et pourquoi), assets Propshaft / Tailwind / Importmap, polices, Turbo.
- [`development/push_notifications.md`](development/push_notifications.md) — notifications push de la PWA : comment ça marche, iPhone et Android, clés VAPID, essais, ce qui reste avant d'ouvrir.
- [`design/color_system.md`](design/color_system.md) — couleurs, règles de design, mobile.

## Operations

- [`operations/production_checklist.md`](operations/production_checklist.md) — **document unique jusqu'à l'ouverture** : accès, comptes et clés à préparer (GitHub, VPS, Scaleway, pCloud, Mailjet, DNS, Umami, Google, Tailscale…), puis étapes dans l'ordre.
- [`operations/deployment.md`](operations/deployment.md) — workflow Kamal dev → staging → prod + règles d'or et troubleshooting (source de vérité) ; premier démarrage, seeds, premier super-admin (§10).
- [`operations/logs.md`](operations/logs.md) — diagnostic staging/prod : Rapports de bug (requêtes + jobs), compte SSH `logs` en lecture seule, logs persistants dans journald.
- [`operations/analytics.md`](operations/analytics.md) — Umami self-hosted (validé en staging, prod à activer).
- [`operations/data_exports.md`](operations/data_exports.md) — exports CSV CRM (lignes de paiement, adhésions, cotisations, présences, dons), permission `exports.run`.
- [`operations/paper_forms_import.md`](operations/paper_forms_import.md) — import unique des fiches d'adhésion papier scannées, lues par une IA locale.
- [`operations/new_association.md`](operations/new_association.md) — installer le logiciel pour une autre association : règles métier fixes, ce qui se change depuis l'admin, dans un fichier ou dans le code, étapes d'installation.
- [`operations/backup_restore.md`](operations/backup_restore.md) — sauvegarde/restauration (Litestream → Scaleway, snapshot nocturne rclone → pCloud, originaux HD de la galerie dans un bucket par environnement).
- [`mailers/mailjet.md`](mailers/mailjet.md) — livraison des emails par environnement (Letter Opener / Mailjet sandbox / Mailjet prod).

## Legacy

- [`legacy/main_reconciliation_plan.md`](legacy/main_reconciliation_plan.md) — plan de réconciliation `main` ← `staging` (archivé le 2026-12-03, fait par #671 ; la suite est dans `operations/production_checklist.md`).

## Documentation interne (équipe)

> Vivant, en évolution. Versionné dans `dev` mais hors de la doc publique. Le dépôt est public : rien de sensible (ni secret, ni IP, ni donnée de membre). Un élément fait est retiré de la todo, un plan clos est supprimé.

- [`internal/todo.md`](internal/todo.md) — backlog produit + dette technique.
