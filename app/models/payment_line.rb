# frozen_string_literal: true

class PaymentLine < ApplicationRecord
  include Priceable

  ALLOWED_ITEM_TYPES = %w[
    Membership
    MembershipType
    MembershipUpgrade
    ContributionFormula
    Contribution
    Donation
  ].freeze

  belongs_to :payment
  belongs_to :item, polymorphic: true, optional: true
  belongs_to :person, optional: true
  has_one :donation_receipt, dependent: :destroy

  validates :amount_cents, presence: true, numericality: { greater_than_or_equal_to: 0 }
  validates :item_type, presence: true, inclusion: { in: ALLOWED_ITEM_TYPES, message: :not_allowed }
  validates :item_id, presence: true
  validates :payment_id, uniqueness: { scope: %i[item_type item_id] }
  # Bénéficiaire obligatoire pour une cotisation : c'est la seule ligne où
  # payeur et bénéficiaire peuvent diverger (paiement multi-bénéficiaires).
  validates :person_id, presence: true, if: -> { item_type == "Contribution" }

  # Ce qu'affiche une liste de lignes (item_description, reçu de don) en quelques requêtes au lieu de
  # plusieurs par ligne. Les lignes « MembershipUpgrade » n'ont plus de modèle : leur item n'est pas chargé.
  def self.preload_for_display(lines)
    resolvable = lines.reject { |line| line.item_type == "MembershipUpgrade" }
    ActiveRecord::Associations::Preloader.new(records: resolvable, associations: :item).call
    ActiveRecord::Associations::Preloader.new(records: lines, associations: :donation_receipt).call
    items = resolvable.filter_map(&:item)
    ActiveRecord::Associations::Preloader.new(records: items.grep(Contribution), associations: :contribution_formula).call
    ActiveRecord::Associations::Preloader.new(records: items.grep(Membership), associations: :membership_type).call
  end

  # Méthodes
  def item_description
    case item_type
    when "Membership"
      description.presence || item&.membership_type&.name || I18n.t("payment_line.item_description.membership_fallback")
    when "MembershipType"
      item&.name || I18n.t("payment_line.item_description.membership_type_fallback")
    when "Contribution"
      if item&.contribution_formula
        item.contribution_formula.duration_humanized
      else
        I18n.t("payment_line.item_description.contribution_fallback")
      end
    when "ContributionFormula"
      item&.duration_humanized || I18n.t("payment_line.item_description.contribution_fallback")
    when "Donation"
      description.presence || I18n.t("payment_line.item_description.donation_fallback")
    else
      item_type.humanize
    end
  end

  def history_description
    case item_type
    when "Membership"
      membership_history_description
    when "Contribution"
      "Cotisation #{item_description}"
    when "ContributionFormula"
      "Cotisation #{item_description}"
    when "Donation"
      description.presence || I18n.t("payment_line.item_description.donation_fallback")
    else
      item_description
    end
  end

  # (amount_euros maintenant dans le module Priceable)

  # Scopes
  scope :memberships, -> { where(item_type: "Membership") }
  scope :contributions, -> { where(item_type: "Contribution") }
  scope :contribution_formulas, -> { where(item_type: "ContributionFormula") }
  scope :membership_types, -> { where(item_type: "MembershipType") }
  scope :donations, -> { where(item_type: "Donation") }
  scope :by_item_type, ->(type) { where(item_type: type) }

  # Méthodes de classe pour créer des lignes de paiement
  def self.create_for_membership!(payment, membership, amount_cents)
    create!(
      payment: payment,
      item: membership,
      person_id: payment.person_id,
      amount_cents: amount_cents,
      description: normalize_membership_name(membership.membership_type.name)
    )
  end

  def self.create_for_contribution_formula!(payment, contribution_formula, amount_cents)
    create!(
      payment: payment,
      item: contribution_formula,
      person_id: payment.person_id,
      amount_cents: amount_cents,
      description: I18n.t("payment_line.descriptions.contribution_formula",
                          name: contribution_formula.name,
                          duration: contribution_formula.preset || contribution_formula.terms)
    )
  end

  def self.create_for_membership_type!(payment, membership_type, amount_cents)
    create!(
      payment: payment,
      item: membership_type,
      person_id: payment.person_id,
      amount_cents: amount_cents,
      description: normalize_membership_name(membership_type.name)
    )
  end

  def self.normalize_membership_name(raw_name)
    name = raw_name.to_s.strip
    return "Adhésion" if name.blank?

    if name.match?(/\A(?:adhesion|adhésion)\b/i)
      normalized = name.gsub(/\A(?:adhesion|adhésion)(?:\s+(?:adhesion|adhésion))+\s+/i, "Adhésion ")
      normalized.gsub(/^adhesion\s+/i, "Adhésion ").gsub(/^adhésion\s+/i, "Adhésion ")
    else
      "Adhésion #{name}"
    end
  end

  private

  def membership_history_description
    return normalized_upgrade_description if upgrade_description?

    self.class.normalize_membership_name(description.presence || item&.membership_type&.name)
  end

  def upgrade_description?
    description.to_s.start_with?("Upgrade d'adhésion", "Passage d'adhésion")
  end

  def normalized_upgrade_description
    text = description.to_s.strip

    if text.start_with?("Passage d'adhésion")
      text
    elsif text.match(/\AUpgrade d'adhésion de (?<from>.+) vers (?<to>.+?)(?:\s+\(plein tarif\))?\z/)
      match = Regexp.last_match
      "Passage d'adhésion : #{match[:from]} -> #{match[:to]}"
    else
      text
    end
  end
end
