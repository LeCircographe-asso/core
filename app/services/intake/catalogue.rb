# frozen_string_literal: true

module Intake
  # Finds in the price list what a form says was bought, from the number (C or U), the pass written and the amount.
  class Catalogue
    # `exact`: the amount on the form is the price of what was found.
    Match = Struct.new(:membership_type, :formula, :exact, keyword_init: true)

    # First match wins: "carnet annuel de 10" is a pack.
    PASSES = {
      "pack10" => /carnet|pack|\b10 (seances|entrees|tickets)/,
      "trimester" => /trim/,
      "annual" => /annuel|annee|\ban\b/,
      "day" => /jour/
    }.freeze
    REDUCED = /redui/

    def match(form)
      types = membership_types(form.circus? ? "circus" : "basic")
      formulas = formulas_for(form["pass_product"])
      type, formula = priced_at(form.amount_cents, types, formulas)
      return Match.new(membership_type: type, formula: formula || formulas.first, exact: true) if type

      # Same choice as the members' CSV import when the amount says nothing: the cheapest.
      reduced = types.find { |candidate| candidate.rate.key == "reduced" } if normalize(form["membership_type"]).match?(REDUCED)
      Match.new(membership_type: reduced || types.first, formula: formulas.first, exact: false)
    end

    private

    # Full price and reduced rate only, like the members' CSV import: the forms know no other.
    def membership_types(category)
      MembershipType.current_versions.joins(:membership_category, :rate).includes(:rate, :membership_category)
                    .where(membership_categories: { key: category }, rates: { key: %w[standard reduced] })
                    .order(:price_cents).to_a
    end

    # Full price first.
    def formulas_for(written)
      return [] if written.blank?

      current = ContributionFormula.current_versions.includes(:rate).sort_by { |formula| [ formula.rate.standard? ? 0 : 1, formula.id ] }
      name = normalize(written)
      same_name = current.select { |formula| normalize(formula.name) == name }
      return same_name if same_name.any?

      preset, = PASSES.find { |_key, words| name.match?(words) }
      preset ? current.select { |formula| formula.preset == preset } : []
    end

    # The total of the form, else the membership alone (the pass may have been paid apart).
    def priced_at(cents, types, formulas)
      return unless cents&.positive?

      types.product(formulas).find { |type, formula| type.price_cents + formula.price_cents == cents } ||
        types.find { |type| type.price_cents == cents }.then { |type| [ type, nil ] if type }
    end

    def normalize(text) = I18n.transliterate(text.to_s).downcase.squish
  end
end
