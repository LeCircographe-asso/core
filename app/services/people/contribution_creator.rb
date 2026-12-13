# frozen_string_literal: true

require "ostruct"

module People
  class ContributionCreator
    include ActiveModel::Model
    include ActiveModel::Attributes

    Result = Struct.new(
      :success?, :contribution, :payment, :errors, :message, keyword_init: true
    )

    attr_accessor :person

    attribute :person_id, :integer
    attribute :contribution_formula_id, :integer
    attribute :payment_method, :string, default: "cash"
    attribute :recorded_by_id, :integer
    attribute :custom_amount_cents, :integer
    attribute :offer_reason, :string
    attribute :donation_cents, :integer
    attribute :purchased_at, :datetime

    validates :contribution_formula_id, presence: true
    validates :payment_method, presence: true, inclusion: { in: %w[cash card cheque transfer offered pending] }
    validate :person_present
    validate :recorded_by_present

    def call
      return failure(I18n.t("services.validation.invalid_data_with_details", details: errors.full_messages.join(", "))) unless valid?

      payer = resolve_person
      recorded_by = resolve_recorded_by

      created = nil
      payment = nil
      ActiveRecord::Base.transaction do
        created = purchase!(recorded_by)
        payment = record_payment!(
          payer: payer,
          recorded_by: recorded_by,
          lines: [ created[:line] ],
          notes: "Paiement pour #{created[:line][:description]}"
        )

        instrument_contribution_created(recorded_by, created)
      end

      success(contribution: created[:contribution], payment: payment, message: I18n.t("services.success.contribution_created"))
    rescue ActiveRecord::RecordNotFound => e
      ActiveSupport::Notifications.instrument("contribution.failed", error: e.message, reason: "record_not_found")
      failure(ErrorMessage.for(e))
    rescue StandardError => e
      Rails.logger.error("[People::ContributionCreator] #{e.class}: #{e.message}\n#{e.backtrace.take(5).join("\n")}")
      ActiveSupport::Notifications.instrument("contribution.failed", error: e.message, reason: "exception")
      failure(ErrorMessage.for(e))
    end

    # Crée la cotisation sans encaisser : renvoie la cotisation et la ligne de paiement à régler.
    # #call l'encaisse seule ; FrontDesk::Checkout la regroupe avec le reste du passage au comptoir.
    # Lève une erreur (à appeler dans une transaction).
    def purchase!(recorded_by = resolve_recorded_by)
      validate!
      # Takes the write lock and drops cached reads, so that two sales at once cannot both pass the check.
      beneficiary = resolve_person.reload
      contribution_formula = ContributionFormula.find(contribution_formula_id)

      People::OfferPolicy.validate!(
        recorded_by: recorded_by,
        person: beneficiary,
        offer_type: "contribution",
        offer_reason: offer_reason,
        contribution_formula: contribution_formula
      ) if payment_method == "offered"

      raise I18n.t("membership_types.circus_required_for_contribution", category: MembershipType.category_name(:circus)) unless beneficiary.can_buy_contribution_formulas?

      # Garde-fou métier : une cotisation active et utilisable couvre déjà les entraînements
      # libres, quelle que soit sa durée (ex. un annuel actif rend un daily redondant). Un
      # nouvel achat dans cet état n'est jamais légitime — passer par le passage de formule
      # (upgrade) si l'intention est de changer de formule, pas par un nouvel achat.
      if beneficiary.usable_contributions.exists?
        raise "#{beneficiary.full_name} a déjà une cotisation active — utilisez le passage de formule (upgrade) plutôt qu'un nouvel achat."
      end

      contribution = beneficiary.contributions.create!(
        People::ContributionPayloadBuilder.call(contribution_formula)
          .merge(contribution_formula: contribution_formula, status: :active, purchased_at: purchased_at || Time.current)
      )

      {
        contribution: contribution,
        line: {
          item_type: "Contribution",
          item_id: contribution.id,
          person_id: beneficiary.id,
          amount_cents: amount_for(contribution_formula.price_cents),
          description: payment_description(contribution_formula.name)
        }
      }
    end

    private

    def resolve_person
      return person if person.present?
      raise ActiveRecord::RecordNotFound, "Person not found" if person_id.blank?

      Person.find(person_id)
    end

    def resolve_recorded_by
      return User.find(recorded_by_id) if recorded_by_id.present?

      raise ActiveRecord::RecordNotFound, "Recorded_by user not provided" unless Current.respond_to?(:user) && Current.user.present?

      Current.user
    end

    def amount_for(base_price_cents)
      return custom_amount_cents || 0 if payment_method == "offered"

      base_price_cents
    end

    def payment_description(name)
      payment_method == "offered" ? "Cotisation offerte #{name}" : "Cotisation #{name}"
    end

    def record_payment!(payer:, recorded_by:, lines:, notes:)
      all_lines = lines.dup

      if normalized_donation_cents.present?
        all_lines << {
          item_type: "Donation",
          amount_cents: normalized_donation_cents,
          description: I18n.t("payment_line.item_description.donation_fallback")
        }
      end

      payment_result = People::PaymentRecorder.new(
        person: payer,
        recorded_by: recorded_by,
        payment_method: payment_method,
        status: "success",
        notes: notes,
        offer_reason: offer_reason,
        total_cents: all_lines.sum { |line| line[:amount_cents].to_i },
        payment_lines: all_lines
      ).call

      raise payment_result.message unless payment_result.success?

      payment_result.payment
    end

    def normalized_donation_cents
      cents = donation_cents.to_i
      cents.positive? ? cents : nil
    end

    def instrument_contribution_created(recorded_by, created)
      ActiveSupport::Notifications.instrument(
        "contribution.created",
        person_id: created[:contribution].person_id,
        contribution_id: created[:contribution].id,
        contribution_formula: created[:contribution].contribution_formula.name,
        payment_method: payment_method,
        recorded_by_id: recorded_by.id,
        amount_cents: created[:line][:amount_cents]
      )
    end

    def success(contribution:, payment:, message:)
      Result.new(success?: true, contribution: contribution, payment: payment, errors: [], message: message)
    end

    def failure(message, errors = nil)
      Result.new(success?: false, contribution: nil, payment: nil, errors: Array(errors || message), message: message)
    end

    def person_present
      return if person.present? || person_id.present?

      errors.add(:person, :blank)
    end

    def recorded_by_present
      return if recorded_by_id.present? || (Current.respond_to?(:user) && Current.user.present?)

      errors.add(:recorded_by_id, :blank)
    end
  end
end
