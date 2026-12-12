# frozen_string_literal: true

class Current < ActiveSupport::CurrentAttributes
  attribute :session, :feature_flag_states
  delegate :user, to: :session, allow_nil: true
end
