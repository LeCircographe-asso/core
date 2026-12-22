# frozen_string_literal: true

module Dateable
  extend ActiveSupport::Concern

  # Méthodes de classe pour les scopes temporels
  class_methods do
    def dateable_column(date_attr)
      key = date_attr.to_s
      raise ArgumentError, "Unknown column #{key.inspect}" unless columns_hash.key?(key)

      arel_table[key]
    end

    # Scopes de période. Colonne date : bornes en jours ; colonne datetime : journée entière
    # incluse (jusqu'à 23:59:59.999…), ce qu'une borne Date (= minuit) ratait sur le dernier jour.
    # Par défaut : la colonne `date` si le modèle en a une, sinon `created_at`.
    def today(date_attr = nil)
      within_period(date_attr, :all_day)
    end

    def this_week(date_attr = nil)
      within_period(date_attr, :all_week)
    end

    def this_month(date_attr = nil)
      within_period(date_attr, :all_month)
    end

    def this_year(date_attr = :created_at)
      within_period(date_attr, :all_year)
    end

    def within_period(date_attr, period)
      column = (date_attr || (columns_hash.key?("date") ? "date" : "created_at")).to_s
      dateable_column(column)
      clock = columns_hash[column].type == :date ? Date.current : Time.current
      where(column => clock.public_send(period))
    end

    def upcoming(date_attr = :date)
      c = dateable_column(date_attr)
      if columns_hash.key?(date_attr.to_s) && columns_hash[date_attr.to_s].type == :datetime
        where(c.gteq(Time.zone.now))
      else
        where(c.gteq(Date.current))
      end
    end

    def past(date_attr = :date)
      c = dateable_column(date_attr)
      if columns_hash.key?(date_attr.to_s) && columns_hash[date_attr.to_s].type == :datetime
        where(c.lt(Time.zone.now))
      else
        where(c.lt(Date.current))
      end
    end

    def by_date_range(start_date, end_date, date_attr = :created_at)
      c = dateable_column(date_attr)
      where(c.gteq(start_date).and(c.lteq(end_date)))
    end
  end
end
