# frozen_string_literal: true

module People
  # Le paiement manquant d'une adhésion déjà en base : l'import, ou une saisie à la main, ne savait pas combien
  # ni comment elle avait été payée. Une vente passe par l'accueil (FrontDesk::Checkout), jamais par ici.
  class MembershipPaymentRecorder < BaseService
    attribute :membership_id, :integer
    attribute :recorded_by_id, :integer
    attribute :amount_cents, :integer, default: 0
    attribute :payment_method, :string
    attribute :paid_on, :date
    attribute :offer_reason, :string
    attribute :notes, :string

    validates :payment_method, inclusion: { in: Payment.payment_methods.keys }
    validates :amount_cents, numericality: { greater_than: 0 }, unless: :offered?
    validates :offer_reason, presence: true, if: :offered?
    validate :paid_on_plausible

    def call
      return failure(I18n.t("services.errors.insufficient_permissions.generic")) unless recorded_by.can?("payments.correct")
      return failure(errors.full_messages.to_sentence) unless valid?

      membership.with_lock do
        next failure(I18n.t("services.errors.membership_already_paid")) unless Membership.without_payment.exists?(membership.id)

        result = record
        next failure(result.message) unless result.success?

        # Pas de champ « date de paiement » : created_at porte la vraie date, comme à l'import.
        result.payment.update_column(:created_at, paid_on) # rubocop:disable Rails/SkipsModelValidations
        success(payment: result.payment)
      end
    end

    private

    def membership = @membership ||= Membership.find(membership_id)

    def recorded_by = @recorded_by ||= User.find(recorded_by_id)

    def offered? = payment_method == "offered"

    def record
      cents = offered? ? 0 : amount_cents
      PaymentRecorder.new(
        person: membership.person, recorded_by_id: recorded_by.id, payment_method:, status: "success", total_cents: cents,
        notes: notes.presence, offer_reason:,
        payment_lines: [ { item_type: "Membership", item_id: membership.id, amount_cents: cents, description: membership.membership_type.name } ]
      ).call
    end

    # Payée au plus un an avant son début (renouvellement anticipé) : arrête une année mal tapée.
    def paid_on_plausible
      return errors.add(:paid_on, :blank) if paid_on.blank?

      first = membership.started_at.to_date - 1.year
      errors.add(:paid_on, I18n.t("services.errors.paid_on_out_of_range", from: I18n.l(first), to: I18n.l(Date.current))) unless paid_on.between?(first, Date.current)
    end
  end
end
