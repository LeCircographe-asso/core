# Migration de Vocabulaire — DDD-light

> **Statut** : phase 0–3 terminées. Phase 4 (cleanup) ouverte.
> **Vocabulaire cible** : [`../glossary.md`](../glossary.md).

---

## Phases (ordre canonique)

### ✅ Phase 0 — Quick wins (zéro impact DB) — fait
- ✅ Renommé `User#inferior_rights` → `User#subordinate_roles` (sans alias rétro-compat).
- ✅ Renommé `User#active_subscription?` → `User#active_membership?` (sans alias rétro-compat).
- Supprimer logs de debug oubliés (`Rails.logger.debug` orphelins, `puts`).
- ✅ **Tests à mettre à jour** : remplacé les usages existants.

### ✅ Phase 1 — Donations propres — fait côté code
- ✅ `People::PaymentCreator` : la réécriture `item_type: "Donation" → "Payment"` **n'existe plus** sur le chemin simple.
- ✅ Migration DB appliquée : `remove_column :payments, :donation` (colonne absente de `db/schema.rb`).
- ✅ `PaymentLine::ALLOWED_ITEM_TYPES` n'accepte plus `SubscriptionPlan` / `BookOfEntry`.
- Reste en surveillance continue (pas un chantier de code) : `Admin::HealthReport#legacy_donation_lines` détecte en prod les `PaymentLine` avec `item_type: "Payment"` résiduelles — voir [`internal/todo.md`](../internal/todo.md) « Confirmer en production qu'aucune `PaymentLine` legacy de don ne subsiste ».

### ✅ Phase 2 — Composant cosmétique — fait
- ✅ Renommé `SubscriptionStatusBadgeComponent` → `ContributionStatusBadgeComponent` (`app/components/contribution_status_badge_component.rb`).
- Pas d'impact DB ni service.

### ✅ Phase 3 — Renommage modèles + DB — fait
- DB : tables `contribution_formulas` et `contributions` en place (`db/schema.rb`), colonnes `book_of_entry_id`/`subscription_plan_id` renommées.
- Code : plus aucune référence à `SubscriptionPlan` / `BookOfEntry` dans `app/` (modèles, services `People::Contribution*`, méthodes `Person#*contribution*`).
- ✅ Validation `PaymentLine` ne pas accepter `SubscriptionPlan` / `BookOfEntry`.

### ⚠️ Phase 4 — Cleanup legacy — à faire
- [x] *(fait 2026-12-01)* `EventAttendee` supprimée (jamais utilisée ; billetterie externe via `Event#ticketing_url`).
- [ ] Supprimer les derniers termes legacy restants (hors « newsletter subscription »).
- [x] *(fait 2026-12-01)* Renommer la clé d'enum `User.system_role` `web_visitor` → `no_role` (« Aucun rôle »). Le rôle est une fonction staff, `web_visitor` désigne en réalité l'absence de rôle. Valeur entière `3` inchangée en base : renommage code seul (app, specs, seeds, locales, docs), aucune migration de données. `none` exclu (conflit avec `User.none`), `nil` écarté (nullabilité à gérer partout). Libellé « Aucun rôle » déjà en place depuis 2026-10-03. Seule exception : `bug_reports.reporter_role`, copie texte du rôle, migrée par `db/migrate/20261201120000_rename_web_visitor_reporter_role.rb` (réversible).
- ✅ Champ `donation` de `payments` déjà supprimé.

---

## 6. Documents liés

- [../glossary.md](../glossary.md) — vocabulaire canonique.
- [../domain_model.md](../domain_model.md) — modèle de domaine.
- [../payments.md](../payments.md) — paiements et dons.
- [../domain/business_logic.md](../domain/business_logic.md) — règles métier.
- [../architecture/services.md](../architecture/services.md) — services.
