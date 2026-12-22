# frozen_string_literal: true

# Catalogue dont le prix change par versions : MembershipType et ContributionFormula.
# Le modèle fournit `purchases` (les achats faits sur cette version) et `newer_version_message`.
module Versionable
  extend ActiveSupport::Concern

  included do
    scope :current_versions, -> { where(effective_until: nil) }
    scope :effective_on, ->(date) { where("effective_from <= ? AND (effective_until IS NULL OR effective_until >= ?)", date, date) }
    scope :price_history, -> { order(:effective_from, :version) }
  end

  # Vérifier si c'est la version actuelle
  def current_version?
    effective_until.nil?
  end

  # Vérifier si c'est une version expirée
  def expired_version?
    effective_until.present? && effective_until < Date.current
  end

  # Vérifier si c'est une version future
  def future_version?
    effective_from.present? && effective_from > Date.current
  end

  # Change de prix. Si la version courante n'a jamais été vendue, la correction
  # se fait en place — pas de nouvelle ligne, le catalogue reste propre. Si elle
  # a déjà été vendue, on ferme cette version et on en ouvre une nouvelle (les
  # achats existants gardent leur ancien prix, inchangé). Dans tous les cas, la
  # tentative est tracée dans PriceChangeLog — y compris les corrections
  # mergées, pour garder une trace consultable des tarifs testés mais jamais
  # vendus. Tout ou rien : un prix refusé laisse l'ancienne version en vente.
  def create_price_change!(new_price_cents, effective_from: Date.current, reason: nil, user: nil)
    old_price_cents = price_cents

    transaction do
      result = if purchases.empty?
        update!(price_cents: new_price_cents, change_reason: reason, created_by_user: user)
        self
      else
        open_next_version!(new_price_cents, effective_from:, reason:, user:)
      end

      PriceChangeLog.log(self, user, result.equal?(self) ? "merged" : "versioned",
                          old_price_cents: old_price_cents, new_price_cents: new_price_cents, reason: reason)

      result
    end
  end

  # Ferme la version courante sans en ouvrir de nouvelle : elle n'est plus
  # proposée aux nouveaux achats (exclue de current_versions) mais les achats
  # déjà faits dessus restent intacts.
  def archive!(effective_until: Date.current, user: nil)
    transaction do
      update!(effective_until: effective_until)
      PriceChangeLog.log(self, user, "archived", price_cents: price_cents)
    end
    self
  end

  # Rouvre une version archivée par erreur. Refuse si une version plus
  # récente du même nom est déjà courante — on ne veut jamais deux versions
  # « current » simultanées pour un même nom.
  def unarchive!(user: nil)
    if competing_versions.current_versions.where.not(id: id).exists?
      errors.add(:base, newer_version_message)
      raise ActiveRecord::RecordInvalid, self
    end

    transaction do
      update!(effective_until: nil)
      PriceChangeLog.log(self, user, "unarchived", price_cents: price_cents)
    end
    self
  end

  # Un nom déjà utilisé par une ligne archivée reprend sa suite de versions.
  def continue_archived_versions
    self.version = same_name_versions.maximum(:version).to_i + 1 unless same_name_versions.current_versions.exists?
  end

  def price_evolution
    same_name_versions.price_history
  end

  def price_change_percentage(from_date, to_date)
    old_price = same_name_versions.where(effective_from: from_date).first&.price_cents
    new_price = same_name_versions.where(effective_from: to_date).first&.price_cents

    return nil unless old_price && new_price && old_price.positive?

    ((new_price - old_price).to_f / old_price * 100).round(2)
  end

  private

  # Les lignes qui ne doivent pas être en vente en même temps que celle-ci.
  def competing_versions
    same_name_versions
  end

  def same_name_versions
    self.class.where(name: name)
  end

  def open_next_version!(new_price_cents, effective_from:, reason:, user:)
    update!(effective_until: effective_from - 1.day)

    dup.tap do |new_version|
      new_version.update!(
        version: version + 1,
        price_cents: new_price_cents,
        effective_from: effective_from,
        effective_until: nil,
        created_by_user: user,
        change_reason: reason
      )
    end
  end
end
