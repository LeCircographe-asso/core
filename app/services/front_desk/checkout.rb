# frozen_string_literal: true

module FrontDesk
  # Passage au comptoir : adhésions, cotisations et don de plusieurs personnes réglés en UN paiement
  # (un payeur, une ligne par bénéficiaire), puis pointage du jour. Sans rien à régler, le passage
  # se résume au pointage, sans paiement. Règles : docs/domain/happy_path_flows.md §8.
  #
  #   FrontDesk::Checkout.new(
  #     recorded_by: Current.user, payer_id: parent.id, payment_method: "card", donation_cents: 500,
  #     items: [ { person_id: child.id, membership_type_id: 3, contribution_formula_id: 7, check_in: true } ]
  #   ).call
  class Checkout
    include ActiveModel::Model
    include ActiveModel::Attributes

    Result = Struct.new(:success?, :payment, :memberships, :contributions, :attendances, :warnings, :message, keyword_init: true)

    PAYMENT_METHODS = %w[cash card cheque transfer offered].freeze

    attr_accessor :recorded_by

    attribute :payer_id, :integer
    attribute :items, default: -> { [] }
    attribute :donation_cents, :integer
    attribute :payment_method, :string, default: "cash"
    attribute :offer_reason, :string
    attribute :request_uuid, :string

    validates :payer_id, :recorded_by, presence: true
    validates :payment_method, inclusion: { in: PAYMENT_METHODS }
    validate :cart_has_something_to_record
    validate :cart_people_unique

    def call
      return failure(errors.full_messages.to_sentence) unless valid?

      sale = ActiveRecord::Base.transaction { record_sale! }
      attendances, warnings = check_in(sale[:check_in_people])
      # Ni vente ni présence : ce n'est pas un passage, on dit pourquoi.
      return failure(warnings.to_sentence) if sale[:payment].nil? && attendances.empty?

      ActiveSupport::Notifications.instrument(
        "front_desk.checkout",
        payment_id: sale[:payment]&.id, payer_id: payer.id, recorded_by_id: recorded_by.id,
        people_count: cart.size, attendances_count: attendances.size
      )

      Result.new(success?: true, payment: sale[:payment], memberships: sale[:memberships],
                 contributions: sale[:contributions], attendances: attendances, warnings: warnings,
                 message: I18n.t("services.front_desk_checkout.success"))
    # Erreurs métier levées par les services d'achat (raise "…"), validations et enregistrements
    # introuvables : la transaction est annulée, rien n'est vendu. Un bug (NoMethodError…) remonte.
    rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotFound, ActiveModel::ValidationError, RuntimeError => e
      failure(ErrorMessage.for(e))
    end

    private

    def record_sale!
      memberships = []
      contributions = []
      lines = []

      cart.each do |entry|
        if entry[:membership_type]
          purchase = purchase_membership!(entry[:person], entry[:membership_type])
          memberships << purchase[:membership]
          lines << purchase[:line]
        end

        next unless entry[:contribution_formula]

        purchase = purchase_contribution!(entry[:person], entry[:contribution_formula])
        contributions << purchase[:contribution]
        lines << purchase[:line]
      end

      lines << donation_line if donation_cents.to_i.positive?

      { payment: (record_payment!(lines) if lines.any?), memberships: memberships, contributions: contributions,
        check_in_people: cart.select { |entry| entry[:check_in] }.pluck(:person) }
    end

    def purchase_membership!(person, membership_type)
      case person.membership_purchase_kind(membership_type)
      when :new
        membership_creator(person, membership_type).purchase!
      when :renewal
        membership_creator(person, membership_type, started_at: person.current_membership.ended_at + 1.day).purchase!
      when :upgrade
        People::MembershipUpgrader.new(person: person, new_membership_type_id: membership_type.id, **payment_attributes).purchase!
      else
        raise I18n.t("services.front_desk_checkout.membership_already_covered", name: person.full_name)
      end
    end

    def membership_creator(person, membership_type, started_at: nil)
      People::MembershipCreator.new(person: person, membership_type_id: membership_type.id, started_at: started_at, **payment_attributes)
    end

    def purchase_contribution!(person, contribution_formula)
      People::ContributionCreator.new(
        person: payer,
        beneficiaries: [ { person: person, contribution_formula: contribution_formula } ],
        **payment_attributes
      ).purchase!(recorded_by).first
    end

    def payment_attributes
      { payment_method: payment_method, offer_reason: offer_reason, recorded_by_id: recorded_by.id }
    end

    def donation_line
      { item_type: "Donation", person_id: payer.id, amount_cents: donation_cents.to_i, description: I18n.t("payment_line.item_description.donation_fallback") }
    end

    def record_payment!(lines)
      result = People::PaymentRecorder.new(
        person: payer,
        recorded_by: recorded_by,
        payment_method: payment_method,
        status: "success",
        notes: "Accueil : #{lines.pluck(:description).join(', ')}",
        offer_reason: offer_reason,
        request_uuid: request_uuid,
        total_cents: lines.sum { |line| line[:amount_cents].to_i },
        payment_lines: lines
      ).call
      raise result.message unless result.success?

      result.payment
    end

    # Après la vente (D5) : un pointage impossible n'annule rien, il devient un avertissement.
    def check_in(people)
      people.each_with_object([ [], [] ]) do |person, (attendances, warnings)|
        if person.attendances.at_training.exists?(date: Date.current)
          warnings << I18n.t("services.front_desk_checkout.already_present", name: person.full_name)
          next
        end

        visitor = person.basic_visitor?
        contribution = person.contributions.usable.detect(&:can_use?) unless visitor
        unless contribution || visitor
          warnings << I18n.t("services.front_desk_checkout.no_usable_contribution", name: person.full_name)
          next
        end

        result = AttendanceManagement::CheckInService.new(person_id: person.id, contribution_id: contribution&.id).call
        if result.success?
          attendances << result.attendance
        else
          warnings << I18n.t("services.front_desk_checkout.check_in_failed", name: person.full_name, message: result.message)
        end
      end
    end

    def payer
      @payer ||= Person.find(payer_id)
    end

    def cart
      @cart ||= Array(items).map do |item|
        item = item.to_h.symbolize_keys
        {
          person: Person.find(item[:person_id]),
          membership_type: item[:membership_type_id].presence && MembershipType.find(item[:membership_type_id]),
          contribution_formula: item[:contribution_formula_id].presence && ContributionFormula.find(item[:contribution_formula_id]),
          check_in: ActiveModel::Type::Boolean.new.cast(item[:check_in]) || false
        }
      end
    end

    def cart_has_something_to_record
      return if donation_cents.to_i.positive?
      return if cart.any? { |entry| entry[:membership_type] || entry[:contribution_formula] || entry[:check_in] }

      errors.add(:base, I18n.t("services.front_desk_checkout.nothing_to_record"))
    end

    def cart_people_unique
      person_ids = Array(items).map { |item| item.to_h.symbolize_keys[:person_id].to_s }
      return if person_ids.uniq.size == person_ids.size

      errors.add(:base, I18n.t("services.front_desk_checkout.duplicate_person"))
    end

    def failure(message)
      Result.new(success?: false, payment: nil, memberships: [], contributions: [], attendances: [], warnings: [], message: message)
    end
  end
end
