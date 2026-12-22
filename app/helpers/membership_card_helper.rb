# frozen_string_literal: true

# The name on the member card (`shared/_member_card`).
module MembershipCardHelper
  def membership_card_display_name(user)
    user.full_name.presence || "Membre #{user.id}"
  end
end
