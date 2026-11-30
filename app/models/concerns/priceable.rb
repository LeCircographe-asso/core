# frozen_string_literal: true

module Priceable
  extend ActiveSupport::Concern

  EURO_AMOUNT = /-?\d+(?:[.,]\d+)?/

  # Converts a user-entered euro amount ("19.99", "19,99", "1 234,50 €", 19.99) to integer cents.
  # BigDecimal keeps the amount exact: with floats, 19.99 * 100 is 1998.999... and `.to_i` loses a cent.
  # Blank or unparseable input gives 0, like the former `to_f` conversion.
  def self.euros_to_cents(value)
    amount = value.to_s.gsub(/[[:space:]]/, "")[EURO_AMOUNT]
    return 0 unless amount

    (BigDecimal(amount.tr(",", ".")) * 100).round.to_i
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

  def total_euros
    price_euros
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

  def formatted_price
    "#{price_euros}€"
  end

  def name_with_price
    "#{name} - #{formatted_price}"
  end

  # Méthodes de classe pour les conversions
  class_methods do
    def cents_to_euros(cents)
      cents / 100.0
    end

    def euros_to_cents(euros)
      Priceable.euros_to_cents(euros)
    end
  end
end
