# frozen_string_literal: true

module MemberNumbers
  class Suggester < BaseService
    attribute :membership_type, :string, default: "BASIQUE"

    def call
      suggested_number = MemberNumbers.generate(membership_type)

      success(
        suggested_number: suggested_number,
        membership_type: membership_type,
        message: "Suggested member number successfully"
      )
    rescue StandardError => e
      Rails.logger.error "[MemberNumbers::Suggester] Error: #{e.message}"
      failure(ErrorMessage.for(e))
    end

    # success et failure hérités de BaseService
  end
end
