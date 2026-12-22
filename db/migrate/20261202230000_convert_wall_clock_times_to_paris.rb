# frozen_string_literal: true

# L'application passait par UTC : une heure saisie à Paris (« 20:00 ») était stockée telle quelle
# (20:00 UTC). Avec `config.time_zone = "Europe/Paris"`, ces lignes s'afficheraient 1 h ou 2 h trop
# tard : on les convertit pour que l'heure affichée ne change pas.
#
# Les horodatages automatiques (created_at, purchased_at…) sont déjà de vrais instants UTC, et les
# colonnes `time` d'opening_hours ne sont pas converties par Rails : ni les uns ni les autres ne bougent.
class ConvertWallClockTimesToParis < ActiveRecord::Migration[8.1]
  PARIS = ActiveSupport::TimeZone["Europe/Paris"]
  UTC = ActiveSupport::TimeZone["UTC"]
  DAY_PASS = 0

  # Colonnes toujours issues d'une saisie ou d'une heure murale calculée.
  TYPED_COLUMNS = { "events" => %w[date ends_at], "attendance_lists" => %w[start_date end_date] }.freeze

  def up
    reinterpret_all(from: UTC, to: PARIS)
  end

  def down
    reinterpret_all(from: PARIS, to: UTC)
  end

  private

  def reinterpret_all(from:, to:)
    TYPED_COLUMNS.each do |table, columns|
      columns.each { |column| convert_column(table, column) { |value| reinterpret(value, from, to) } }
    end
    convert_contributions(from, to)
  end

  # Bornes de jour seulement : un expires_at à une autre heure est un vrai instant.
  def convert_contributions(from, to)
    rows = select_rows(<<~SQL.squish)
      SELECT c.id, c.expires_at, c.purchased_at, f.duration
      FROM contributions c INNER JOIN contribution_formulas f ON f.id = c.contribution_formula_id
      WHERE c.expires_at IS NOT NULL
    SQL

    rows.each do |id, raw_expires_at, raw_purchased_at, duration|
      expires_at = UTC.parse(raw_expires_at.to_s)
      wall_clock = expires_at.in_time_zone(from)
      next unless wall_clock.strftime("%T").in?(%w[00:00:00 23:59:59])

      converted = day_pass_expiration(raw_purchased_at, duration, wall_clock, from, to) || reinterpret(expires_at, from, to)
      store_time("contributions", "expires_at", id, converted)
    end
  end

  # Un pass journée expire à la fin de son jour d'achat (validation de Contribution), jour qui
  # peut changer avec le fuseau : achat à 00:30 à Paris = la veille en UTC.
  def day_pass_expiration(raw_purchased_at, duration, wall_clock, from, to)
    return unless duration == DAY_PASS

    purchased_at = UTC.parse(raw_purchased_at.to_s)
    return unless wall_clock.to_i == purchased_at.in_time_zone(from).end_of_day.to_i

    purchased_at.in_time_zone(to).end_of_day.change(usec: wall_clock.usec)
  end

  def convert_column(table, column)
    rows = select_rows("SELECT id, #{column} FROM #{table} WHERE #{column} IS NOT NULL")
    rows.each { |id, raw| store_time(table, column, id, yield(UTC.parse(raw.to_s))) }
  end

  # Même heure affichée, autre fuseau.
  def reinterpret(time, from, to)
    wall = time.in_time_zone(from)
    to.local(wall.year, wall.month, wall.day, wall.hour, wall.min, wall.sec + wall.subsec)
  end

  def store_time(table, column, id, time)
    connection.execute("UPDATE #{table} SET #{column} = #{connection.quote(time.utc)} WHERE id = #{id.to_i}")
  end
end
