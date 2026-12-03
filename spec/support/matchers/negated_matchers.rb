# frozen_string_literal: true

# Compound expectations such as `change(...).and not_have_enqueued_mail(...)`.
RSpec::Matchers.define_negated_matcher :not_have_enqueued_mail, :have_enqueued_mail
RSpec::Matchers.define_negated_matcher :not_change, :change
