# frozen_string_literal: true

# Be sure to restart your server when you modify this file.

# Add new inflection rules using the following format. Inflections
# are locale specific, and you may define rules for as many different
# locales as you wish. All of these examples are active by default:
# ActiveSupport::Inflector.inflections(:en) do |inflect|
#   inflect.plural /^(ox)$/i, "\\1en"
#   inflect.singular /^(ox)en/i, "\\1"
#   inflect.irregular "person", "people"
#   inflect.uncountable %w( fish sheep )
# end

# These inflection rules are supported but not enabled by default:
# ActiveSupport::Inflector.inflections(:en) do |inflect|
#   inflect.acronym "RESTful"
# end

# Pluriel français pour le helper de vue pluralize(count, "cotisation"), qui passe I18n.locale.
# Sans règle :fr il rendait le mot tel quel (« 2 cotisation »). Les noms de tables et de classes
# restent en :en (String#pluralize), ces règles ne les touchent pas.
ActiveSupport::Inflector.inflections(:fr) do |inflect|
  inflect.plural(/$/, "s")
  inflect.plural(/(s|x|z)$/i, '\1')
  inflect.plural(/(eau|eu)$/i, '\1x')
  inflect.plural(/al$/i, "aux")
end
