# frozen_string_literal: true

module Exports
  module Catalog
    ALL = [ Payments, PaymentLines, Memberships, Contributions, Attendances, Donations, MemberSheet ].freeze

    def self.fetch(key)
      ALL.find { |export| export.key == key.to_s } || raise(ActiveRecord::RecordNotFound, "Unknown export: #{key}")
    end
  end
end
