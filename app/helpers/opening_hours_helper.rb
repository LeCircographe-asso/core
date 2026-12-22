# frozen_string_literal: true

module OpeningHoursHelper
  # Méthode d'instance pour les contrôleurs qui incluent ce module
  delegate :default_opening_hours, to: :OpeningHoursHelper

  # Méthode de module accessible directement
  def self.default_opening_hours
    OpeningHour::DEFAULT_SCHEDULE.dup
  end

  def current_opening_hours
    OpeningHour.schedule_hash
  rescue ActiveModel::MissingAttributeError, NoMethodError
    default_opening_hours
  end

  def current_exceptional_closure
    ExceptionalClosure.current
  rescue ActiveModel::MissingAttributeError, NoMethodError
    nil
  end

  # Le jour même en deux lignes : { value: "14:00 - 22:00" ou "Fermé", detail: … }. Fermé, le détail
  # dit pourquoi (fermeture exceptionnelle) ou quand revenir (prochain jour ouvert).
  def today_opening(schedule, closure)
    closed = I18n.t("views.shared.opening_hours.closed")
    if closure&.in_effect?
      until_date = closure.ends_on && I18n.t("views.shared.opening_hours.until", date: I18n.l(closure.ends_on, format: "%-d %B"))
      reason = closure.label.presence || I18n.t("views.shared.opening_hours.exceptional_closure")
      return { value: closed, detail: [ reason, until_date ].compact.join(" ") }
    end

    hours = schedule[OpeningHour.today_key]
    return { value: hours, detail: I18n.t("views.shared.opening_hours.volunteers") } if open_hours?(hours)

    day, next_hours = (1..6).map { |n| OpeningHour.today_key(Date.current + n) }
                            .filter_map { |key| [ key, schedule[key] ] if open_hours?(schedule[key]) }.first
    { value: closed, detail: day && I18n.t("views.shared.opening_hours.next_opening", day:, hours: next_hours) }
  end

  private

  def open_hours?(hours)
    hours.present? && !hours.casecmp?("fermé")
  end
end
