# frozen_string_literal: true

module Priceable
  extend ActiveSupport::Concern

  # Whole input only: an optional euro sign or "EUR" around a plain number. Anything else is not an amount.
  EURO_AMOUNT = /\A€?(-?\d+(?:[.,]\d+)?)(?:€|EUR)?\z/i

  # Converts a user-entered euro amount ("19.99", "19,99", "1 234,50 €", 19.99) to integer cents.
  # BigDecimal keeps the amount exact: with floats, 19.99 * 100 is 1998.999... and `.to_i` loses a cent.
  # Blank or malformed input ("abc19.99") gives 0, so it never becomes a payment amount by accident.
  def self.euros_to_cents(value)
    amount = value.to_s.gsub(/[[:space:]]/, "")[EURO_AMOUNT, 1]
    return 0 unless amount

    (BigDecimal(amount.tr(",", ".")) * 100).round.to_i
  end

  # Integer cents to a French amount: "7,50 €". The only place that writes an amount for a reader.
  # decimals: :auto hides them on a round amount ("7 €"), true always shows them, false rounds.
  # The options are spelled out: the amount stays the same whatever the locale.
  def self.format_euros(cents, decimals: :auto)
    cents = cents.to_i
    decimals = (cents % 100).nonzero? if decimals == :auto

    ActiveSupport::NumberHelper.number_to_currency(
      cents / 100.0, unit: "€", separator: ",", delimiter: " ", format: "%n %u", precision: decimals ? 2 : 0
    )
  end

  # Conversion centimes <-> euros
  def price_euros
    # Support pour différents noms de colonnes
    cents = if respond_to?(:price_cents)
              price_cents
    elsif respond_to?(:total_cents)
              total_cents
    elsif respond_to?(:amount_cents)
              amount_cents
    else
              0
    end
    cents.nil? ? nil : cents / 100.0
  end

  def price_euros=(value)
    # Support pour différents noms de colonnes
    if respond_to?(:price_cents=)
      self.price_cents = Priceable.euros_to_cents(value)
    elsif respond_to?(:total_cents=)
      self.total_cents = Priceable.euros_to_cents(value)
    elsif respond_to?(:amount_cents=)
      self.amount_cents = Priceable.euros_to_cents(value)
    end
  end
end
