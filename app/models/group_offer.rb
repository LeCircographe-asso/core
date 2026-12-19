# frozen_string_literal: true

# Forfait de groupe : un prix total pour plusieurs adhésions prises ensemble (« Famille de 4 : 25 € »).
# Chacun a sa propre adhésion ; le prix est partagé entre elles au centime (FrontDesk::Checkout).
class GroupOffer < ApplicationRecord
  include Priceable
  include Versionable

  # Une adhésion coûte au moins 1 € : pareil pour chaque part.
  MINIMUM_SHARE_CENTS = 100

  belongs_to :membership_category
  belongs_to :created_by_user, class_name: "User", optional: true
  has_many :payments, dependent: :restrict_with_error
  has_many :price_change_logs, as: :loggable, dependent: :destroy

  normalizes :name, with: ->(value) { value.squish }
  validates :name, presence: true, length: { maximum: 40 }, uniqueness: { scope: :version }
  validates :people_count, numericality: { only_integer: true, in: 2..50 }
  validates :price_cents, numericality: { only_integer: true, greater_than: 0 }
  validates :effective_from, presence: true
  validate :each_share_is_a_real_price

  scope :ordered, -> { order(:people_count, :price_cents, :id) }

  # 25 € à 3 : 8,34 + 8,33 + 8,33.
  def shares
    base, extra = price_cents.divmod(people_count)
    Array.new(people_count) { |index| index < extra ? base + 1 : base }
  end

  private

  def purchases = payments

  def newer_version_message
    I18n.t("activerecord.errors.models.group_offer.newer_version")
  end

  def each_share_is_a_real_price
    return unless price_cents.to_i.positive? && people_count.to_i.positive?

    errors.add(:price_cents, :below_minimum, count: people_count) if price_cents < people_count * MINIMUM_SHARE_CENTS
  end
end
