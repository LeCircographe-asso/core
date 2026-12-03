# Legacy — documentation non normative

> **Statut** : legacy
> **Public cible** : équipe (consultation occasionnelle)
> **Dernière vérification** : 2026-04-27
> **Sources de vérité** : aucune (snapshots datés, non recroisés au code).

Ce dossier regroupe des documents historiques qui ne sont **plus la source de vérité** du projet. Ils sont conservés pour traçabilité, pas pour être consultés au quotidien.

## Règles de lecture

- Le vocabulaire métier peut être ancien (`subscription`, `BookOfEntry`, etc.). La référence canonique reste [`docs/glossary.md`](../glossary.md).
- Les procédures techniques peuvent être obsolètes. Toujours croiser avec la documentation vivante avant d'agir.
- Pour le plan de migration vocabulaire, voir [`docs/migrations/vocabulary_migration.md`](../migrations/vocabulary_migration.md).

## Contenu

- [`production_deployment_plan.md`](production_deployment_plan.md) — snapshot
  one-shot du plan « mode maintenance + accès admin » de 2025-10-12. Pour la
  procédure courante, voir [`../operations/deployment.md`](../operations/deployment.md).
- [`incidents/oct_2025_lessons.md`](incidents/oct_2025_lessons.md) — synthèse
  des sessions de debug staging/production du 11–12 octobre 2025
  (`Propshaft::MissingAssetError`, `/up`, host authorization, optimisations
  Docker, mode maintenance).
- [`main_reconciliation_plan.md`](main_reconciliation_plan.md) — plan de
  réconciliation `main` ← `staging` (sept. 2026), réalisé par la PR #671. La
  suite jusqu'à l'ouverture : [`../operations/production_checklist.md`](../operations/production_checklist.md).

## Pour la documentation vivante

- Index : [`docs/README.md`](../README.md)
- Lexique : [`docs/glossary.md`](../glossary.md)
- Modèle de domaine : [`docs/domain_model.md`](../domain_model.md)
- Paiements : [`docs/payments.md`](../payments.md)
- Migrations : [`docs/migrations/vocabulary_migration.md`](../migrations/vocabulary_migration.md)
