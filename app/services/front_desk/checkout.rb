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
  #
  # `visit` : le contexte, FrontDesk::TrainingVisit par défaut ou FrontDesk::EventVisit.
  class Checkout
    include ActiveModel::Model
    include ActiveModel::Attributes

    Result = Struct.new(:success?, :payment, :payments, :memberships, :contributions, :attendances, :warnings, :message, keyword_init: true)

    PAYMENT_METHODS = %w[cash card cheque transfer offered].freeze
    # Un don est de l'argent reçu : il ne peut pas être « offert ».
    DONATION_PAYMENT_METHODS = (PAYMENT_METHODS - %w[offered]).freeze

    attr_accessor :recorded_by
    attr_writer :visit

    attribute :payer_id, :integer
    attribute :items, default: -> { [] }
    attribute :donation_cents, :integer
    attribute :payment_method, :string, default: "cash"
    # Vente offerte avec un don : le don est encaissé à part, avec son propre moyen de paiement.
    attribute :donation_payment_method, :string, default: "cash"
    attribute :offer_reason, :string
    attribute :request_uuid, :string
    # Forfait de groupe : ses adhésions se règlent au prix du forfait, partagé entre elles.
    attribute :group_offer_id, :integer

    validates :payer_id, :recorded_by, presence: true
    validates :payment_method, inclusion: { in: PAYMENT_METHODS }
    validates :donation_payment_method, inclusion: { in: DONATION_PAYMENT_METHODS }, if: :separate_donation?
    validate :cart_has_something_to_record
    validate :cart_people_unique
    validate :cart_sold_here
    validate :cart_on_sale
    validate :cart_fits_group_offer

    def visit
      @visit ||= TrainingVisit.new
    end

    def call
      return failure(errors.full_messages.to_sentence) unless valid?

      sale = ActiveRecord::Base.transaction { record_sale! }
      attendances, warnings = check_in(sale[:check_ins])
      # Ni vente ni présence : ce n'est pas un passage, on dit pourquoi.
      return failure(warnings.to_sentence) if sale[:payments].empty? && attendances.empty?

      ActiveSupport::Notifications.instrument(
        "front_desk.checkout",
        payment_ids: sale[:payments].map(&:id), payer_id: payer.id, recorded_by_id: recorded_by.id,
        people_count: cart.size, attendances_count: attendances.size
      )

      Result.new(success?: true, payment: sale[:payments].first, payments: sale[:payments], memberships: sale[:memberships],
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
        People::MembershipRequirements.complete(entry[:person], entry[:details])
        entry[:person].save! if entry[:person].changed?
        # Après l'enregistrement : une date de naissance complétée rend un mineur éligible d'office.
        entry[:person].declare_reduced_rate!(**entry[:reduced_rate]) if reduced_rate_sold?(entry)
        entry[:person].save! if entry[:person].changed?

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

      apply_group_offer(lines)
      lines << donation_line if donation_cents.to_i.positive? && !separate_donation?

      payments = []
      payments << record_payment!(lines, group_offer: group_offer) if lines.any?
      payments << record_donation_payment! if separate_donation?

      { payments: payments, memberships: memberships, contributions: contributions,
        check_ins: cart.select { |entry| entry[:check_in] } }
    end

    def purchase_membership!(person, membership_type)
      sale = People::MembershipSale.for(person: person, membership_type: membership_type, starting_on: visit.date, **payment_attributes)
      raise I18n.t("services.front_desk_checkout.membership_already_covered", name: person.full_name) unless sale

      sale.purchase!
    end

    # Les lignes des adhésions du forfait, dans l'ordre du panier, se partagent son prix.
    def apply_group_offer(lines)
      return unless group_offer

      in_group = group_entries.map { |entry| entry[:person].id }
      group_lines = lines.select { |line| line[:item_type] == "Membership" && line[:person_id].in?(in_group) }
      group_lines.zip(group_offer.shares) do |line, share|
        line[:amount_cents] = share
        line[:description] = I18n.t("payment_line.descriptions.group_offer", line: line[:description], name: group_offer.name)
      end
    end

    # Offert : tout est à zéro, un forfait n'y change rien.
    def group_offer
      return if group_offer_id.blank? || payment_method == "offered"

      @group_offer ||= visit.group_offers.find_by(id: group_offer_id)
    end

    def group_entries
      cart.select { |entry| entry[:membership_type]&.membership_category_id == group_offer.membership_category_id }
    end

    def purchase_contribution!(person, contribution_formula)
      sale = People::ContributionSale.for(person: person, contribution_formula: contribution_formula, **payment_attributes)
      raise I18n.t("services.front_desk_checkout.contribution_already_covered", name: person.full_name) unless sale

      sale.purchase!
    end

    def reduced_rate_sold?(entry)
      [ entry[:membership_type], entry[:contribution_formula] ].compact.any?(&:requires_reason?)
    end

    def payment_attributes
      { payment_method: payment_method, offer_reason: reason, recorded_by_id: recorded_by.id }
    end

    def donation_line
      { item_type: "Donation", person_id: payer.id, amount_cents: donation_cents.to_i, description: I18n.t("payment_line.item_description.donation_fallback") }
    end

    # Adhésions et cotisations offertes, don payé : deux paiements, pour que le don compte dans
    # l'argent reçu (Payment.received écarte les paiements offerts).
    def separate_donation?
      payment_method == "offered" && donation_cents.to_i.positive?
    end

    def record_donation_payment!
      record_payment!([ donation_line ], method: donation_payment_method,
                                         uuid: (Digest::UUID.uuid_v5(request_uuid, "donation") if request_uuid.present?))
    end

    def record_payment!(lines, method: payment_method, uuid: request_uuid, group_offer: nil)
      result = People::PaymentRecorder.new(
        person: payer,
        recorded_by: recorded_by,
        payment_method: method,
        status: "success",
        notes: "#{visit.label} : #{lines.pluck(:description).join(', ')}",
        offer_reason: (reason if method == "offered"),
        request_uuid: uuid,
        group_offer: group_offer,
        total_cents: lines.sum { |line| line[:amount_cents].to_i },
        payment_lines: lines
      ).call
      raise result.message unless result.success?

      result.payment
    end

    # Après la vente (D5) : un pointage impossible n'annule rien, il devient un avertissement.
    def check_in(entries)
      entries.each_with_object([ [], [] ]) do |entry, (attendances, warnings)|
        person = entry[:person]
        if visit.present?(person)
          warnings << I18n.t("services.front_desk_checkout.already_present", name: person.full_name)
          next
        end

        attendance, warning = visit.check_in(person, lent_contribution: entry[:lent_contribution])
        attendances << attendance if attendance
        warnings << warning if warning
      end
    end

    def reason
      offer_reason.presence || (visit.default_offer_reason if payment_method == "offered")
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
          lent_contribution: item[:lent_contribution_id].presence && Contribution.find(item[:lent_contribution_id]),
          reduced_rate: { reason: item[:reduced_rate_reason], proof: item[:reduced_rate_proof] },
          check_in: ActiveModel::Type::Boolean.new.cast(item[:check_in]) || false,
          details: item.slice(*People::MembershipRequirements::FIELDS)
        }
      end
    end

    def cart_has_something_to_record
      return if donation_cents.to_i.positive?
      return if cart.any? { |entry| entry[:membership_type] || entry[:contribution_formula] || entry[:check_in] }

      errors.add(:base, I18n.t("services.front_desk_checkout.nothing_to_record"))
    end

    def cart_sold_here
      return if cart.all? do |entry|
        (entry[:membership_type].nil? || visit.sells_membership?(entry[:membership_type])) &&
          (entry[:contribution_formula].nil? || visit.contributions?)
      end

      errors.add(:base, I18n.t("services.front_desk_checkout.not_sold_at_event"))
    end

    # The price list of the screen (current_versions) is the only one that sells.
    def cart_on_sale
      cart.flat_map { |entry| entry.values_at(:membership_type, :contribution_formula) }.compact.uniq.each do |price|
        errors.add(:base, I18n.t("services.front_desk_checkout.no_longer_sold", name: price.name)) unless price.current_version?
      end
    end

    # Le nombre exact : avec une personne de plus, qui paierait le forfait ?
    def cart_fits_group_offer
      return if group_offer_id.blank? || payment_method == "offered"
      return errors.add(:base, I18n.t("services.front_desk_checkout.group_offer_unavailable")) unless group_offer

      if group_entries.size != group_offer.people_count
        errors.add(:base, I18n.t("services.front_desk_checkout.group_offer_mismatch", name: group_offer.name, expected: group_offer.people_count,
                                                                                      category: group_offer.membership_category.name, count: group_entries.size))
      elsif group_offer.price_cents >= group_entries.sum { |entry| entry[:membership_type].price_cents }
        # Comme à l'écran : son prix a pu changer depuis l'ouverture de la page.
        errors.add(:base, I18n.t("services.front_desk_checkout.group_offer_not_cheaper", name: group_offer.name))
      end
    end

    def cart_people_unique
      person_ids = Array(items).map { |item| item.to_h.symbolize_keys[:person_id].to_s }
      return if person_ids.uniq.size == person_ids.size

      errors.add(:base, I18n.t("services.front_desk_checkout.duplicate_person"))
    end

    def failure(message)
      Result.new(success?: false, payment: nil, payments: [], memberships: [], contributions: [], attendances: [], warnings: [], message: message)
    end
  end
end
