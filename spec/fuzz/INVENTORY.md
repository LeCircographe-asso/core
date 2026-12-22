# Fuzz inventory (T1)

> Built by reading the code on 2026-11-26. Every path and name below exists.
> Admin zone guard: `Admin::BaseController#require_admin_zone_access` → `User#can_access_admin_zone?`
> (`super_admin`, `admin`, `volunteer`). Admin-only guard available: `require_admin_rights` (`can_administer?`).

## Role guard summary

| Target | Controller guard beyond admin zone | Service-level role check | Expected by `docs/domain/role_permissions.md` |
|---|---|---|---|
| `admin/payments` create | none | `People::PaymentRecorder`: none | volunteer ❌ |
| `admin/payments` update / destroy / restore | none | `PaymentUpdater` / `PaymentCanceller` / `PaymentRestorer`: `can_administer?` | volunteer ❌ |
| `admin/members/payments` create | none | `PaymentRecorder`: none | volunteer ❌ |
| `admin/donations` create | none | `PaymentRecorder`: none | volunteer ❌ (payment creation) |
| `admin/memberships` create / upgrade | none | `MembershipCreator` / `MembershipUpgrader`: none | volunteer ❌ |
| `admin/memberships` update / destroy | none | `MembershipUpdater` / `MembershipDeactivator`: `can_administer?` | volunteer ❌ |
| `admin/contributions` create / upgrade | none | `ContributionCreator` / `ContributionUpgrader`: none | volunteer ❌ |
| `admin/attendances` | none | n/a | volunteer ✅ |
| `admin/imports` | `authorize_administer!` (`can_administer?`) | n/a | not documented |

## Targets

### `admin/payments` — `app/controllers/admin/payments_controller.rb`
- Actions: `index`, `show`, `edit`, `create`, `update`, `destroy`, `restore`
- Params `payment`: `person_id recorded_by_id total_cents payment_method status notes offer_reason`
  + legacy `payment_id payment_date payment_amount payment_type order_id donation total_payment`
- Index query params: `Admin::PaymentsHelper::PAYMENTS_INDEX_QUERY_KEYS`
  (`person_id status start_date end_date search sort direction items payment_method donations_only`)
- Services: `People::PaymentRecorder` (create), `People::PaymentUpdater`, `People::PaymentCanceller`, `People::PaymentRestorer`
- Notes:
  - `create` books the whole amount as one `PaymentLine` with `item_type: "Donation"` (`direct_payment_lines`).
  - `create` treats `total_cents` as euros: `(total_cents.to_f * 100).to_i` (`normalized_total_cents`).
  - `index` interpolates `sort` and `direction` into `relation.order(...)` (`apply_payments_sort`); only `RecordNotFound` is rescued.
- Invariants: lines sum = `total_cents`; `offer_reason` when `offered`; `PaymentAuditLog` on change; no hard delete.

### `admin/members/payments` — `app/controllers/admin/members/payments_controller.rb`
- Actions: `index`, `show`, `new`, `create`, `update`, `destroy`, `process_payment`
- Params `payment`: `total_cents payment_method status notes recorded_by_id`; raw `params[:payment_lines]` (normalized)
- Services: `People::PaymentRecorder`, `People::PaymentUpdater`, `People::PaymentCanceller`
- Invariants: same as `admin/payments`; payment scoped to `@person`.

### `admin/donations` — `app/controllers/admin/donations_controller.rb`
- Actions: `new`, `create`
- Params `payment`: `payment_amount payment_date payment_type status donation total_payment user_id person_id`
- Service: `People::PaymentRecorder`
- Invariants: line `item_type` = `"Donation"`, never `"Payment"`; lines sum = total.

### `admin/memberships` — `app/controllers/admin/memberships_controller.rb`
- Actions: `index`, `show`, `new`, `edit`, `create`, `update`, `destroy`
- Params (update) `membership`: `person_id membership_type_id payment_method started_at ended_at`
- Params (create) `membership`: `person_id membership_type_id payment_method custom_amount_cents offer_reason upgrade donation_amount`
- Services: `People::MembershipCreator`, `People::MembershipUpgrader`, `People::MembershipUpdater`, `People::MembershipDeactivator`
- Invariants: no overlapping active memberships (model validation on create only, skippable);
  `ended_at > started_at`; no Circus → Basic or same-type upgrade; creation always yields a `Payment`.

### `admin/contributions` — `app/controllers/admin/contributions_controller.rb`
- Actions: `new`, `create`, `beneficiary_search`, `upgrade`
- Params `contribution`: `PURCHASE_ATTRS` (`contribution_formula_id payment_method record_attendance` ...) + `recorded_by_id` forced to `Current.user`
- Services: `People::ContributionCreator`, `People::ContributionUpgrader`
- Invariants: requires active Circus membership; pack10 `sessions_remaining` set; unlimited plans `sessions_remaining` nil; no Day upgrade.

### `admin/attendances` — `app/controllers/admin/attendances_controller.rb`
- Actions: `index`, `show`, `new`, `create`, `destroy`
- Params `attendance`: `person_id date contribution_id attendance_list_id notes`
- Services: `AttendanceManagement::AttendanceCreator`, `AttendanceManagement::AttendanceRemover`
- Invariants: one attendance per person per day; session consumed only if `can_use?`
  (`Attendance#decrement_contribution` also runs `use_session!` in `after_create`); removal refunds the session.

### `admin/imports` — `app/controllers/admin/imports_controller.rb`
- Actions: `index`, `create`
- Params: `csv_file` (upload, read as UTF-8)
- Service: `Imports::MemberImportService`
- Notes: any exception message is rendered to the user (`"Erreur : #{e.message}"`, status 500).

### `registrations` — `app/controllers/registrations_controller.rb` (anonymous)
- Actions: `new`, `create`; `rate_limit` 5/hour; `ensure_public_registration_enabled!`
- Params `user`: `email_address password password_confirmation cgu privacy_policy newsletter_subscribed first_name last_name`
- Service: `Web::UserRegistration`
- Invariants: every `User` has a `Person`; email unique across `Person.email` / `User.email_address`.

### `account_claims` — `app/controllers/account_claims_controller.rb`
- Actions: `new`, `create` (signed in), `confirm`; rate limits 5/hour on create, 3/24h on confirm
- Services: `AccountClaimManagement::AccountClaimCreator`, `AccountClaimManagement::AccountClaimConfirmer`

### `contacts` — `app/controllers/contacts_controller.rb` (anonymous)
- Actions: `create`
- Params: `CONTACT_SUBMISSION_KEYS` (top-level, not nested)
