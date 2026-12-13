# frozen_string_literal: true

require "ostruct"

module People
  class ContributionUpgrader
    include ActiveModel::Model
    include ActiveModel::Attributes

    Result = Struct.new(:success?, :old_contribution, :new_contribution, :payment, :errors, :message, keyword_init: true)

    attr_accessor :person

    attribute :person_id, :integer
    attribute :from_contribution_id, :integer
    attribute :to_formula_id, :integer
    attribute :payment_method, :string, default: "cash"
    attribute :recorded_by_id, :integer
    attribute :offer_reason, :string

    validates :from_contribution_id, presence: true
    validates :to_formula_id, presence: true
    validates :payment_method, presence: true, inclusion: { in: %w[cash card cheque transfer offered] }
    validates :recorded_by_id, presence: true
    validate :person_identifier_present

    def call
      return failure(I18n.t("services.validation.invalid_data_with_details", details: errors.full_messages.join(", "))) unless valid?

      target_person = resolve_person
      result = nil
      ActiveRecord::Base.transaction do
        result = purchase!
        result[:payment] = record_payment!(person: target_person, line: result[:line])
      end

      instrument_upgrade(target_person, result)

      success(
        old_contribution: result[:old_contribution],
        new_contribution: result[:contribution],
        payment: result[:payment],
        message: I18n.t("services.success.contribution_upgraded")
      )
    rescue ActiveRecord::RecordNotFound => e
      failure(ErrorMessage.for(e))
    rescue StandardError => e
      Rails.logger.error("[People::ContributionUpgrader] #{e.class}: #{e.message}\n#{e.backtrace.take(5).join("\n")}")
      failure(ErrorMessage.for(e))
    end

    # Arrête la cotisation en cours et crée la nouvelle sans encaisser : renvoie la ligne de paiement à
    # régler. #call l'encaisse seule ; FrontDesk::Checkout la regroupe avec le reste du passage.
    # Lève une erreur (à appeler dans une transaction).
    def purchase!
      validate!
      target_person = resolve_person
      # Takes the write lock and drops cached reads: a second click sees what the first one did.
      target_person.reload
      raise I18n.t("membership_types.circus_required", category: MembershipType.category_name(:circus)) unless target_person.can_buy_contribution_formulas?

      from_contribution = target_person.contributions.find(from_contribution_id)
      to_formula = ContributionFormula.find(to_formula_id)
      from_name = from_contribution.contribution_formula.name

      raise I18n.t("services.errors.contribution_not_upgradable") unless from_contribution.active?
      unless from_contribution.upgradable_to?(to_formula)
        raise I18n.t("services.errors.contribution_upgrade_not_allowed", from: from_name, to: to_formula.name)
      end

      People::OfferPolicy.validate!(
        recorded_by: resolve_user,
        person: target_person,
        offer_type: "contribution_upgrade",
        offer_reason: offer_reason,
        contribution_formula: to_formula
      ) if payment_method == "offered"

      from_contribution.suspend!(reason: "Upgrade vers #{to_formula.name}")

      new_contribution = target_person.contributions.create!(
        People::ContributionPayloadBuilder.call(to_formula)
          .merge(contribution_formula: to_formula, status: :active, purchased_at: Time.current)
      )

      {
        old_contribution: from_contribution,
        contribution: new_contribution,
        line: {
          item_type: "Contribution",
          item_id: new_contribution.id,
          replaces_id: from_contribution.id,
          person_id: target_person.id,
          # Chaque formule a son propre prix, sans prorata ni crédit sur le temps
          # restant de l'ancienne cotisation — décision actée le 2026-08-19.
          amount_cents: payment_method == "offered" ? 0 : to_formula.price_cents,
          description: "Passage de cotisation : #{from_name} → #{to_formula.name}"
        }
      }
    end

    private

    def resolve_person
      return person if person.present?

      Person.find(person_id)
    end

    def resolve_user
      User.find(recorded_by_id)
    end

    def instrument_upgrade(person, result)
      ActiveSupport::Notifications.instrument(
        "contribution.upgraded",
        person_id: person.id,
        from_contribution_id: from_contribution_id,
        to_formula_id: to_formula_id,
        payment_method: payment_method,
        recorded_by_id: recorded_by_id,
        amount_cents: result[:payment]&.total_cents || 0
      )
    end

    def record_payment!(person:, line:)
      payment_result = People::PaymentRecorder.new(
        person: person,
        recorded_by: resolve_user,
        payment_method: payment_method,
        status: "success",
        notes: line[:description],
        offer_reason: offer_reason,
        total_cents: line[:amount_cents],
        payment_lines: [ line ]
      ).call

      raise payment_result.message unless payment_result.success?

      payment_result.payment
    end

    def person_identifier_present
      errors.add(:person_id, :blank) if person.blank? && person_id.blank?
    end

    def success(old_contribution:, new_contribution:, payment:, message:)
      Result.new(success?: true, old_contribution: old_contribution, new_contribution: new_contribution, payment: payment, errors: [], message: message)
    end

    def failure(message, errors = nil)
      Result.new(success?: false, old_contribution: nil, new_contribution: nil, payment: nil, errors: Array(errors || message), message: message)
    end
  end
end
