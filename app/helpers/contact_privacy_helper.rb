# frozen_string_literal: true

# Contact details of members (email, phone, address, birth date) are shown to admins; a volunteer
# gets them on request, on the member page only (Admin::Members::ContactRevealsController).
module ContactPrivacyHelper
  def contact_details_visible?
    Current.user&.can?("members.read_contact") || false
  end

  # « o•••@example.org »: enough to check one sends to the right address, not enough to copy it.
  def masked_email(email)
    name, domain = email.to_s.split("@", 2)
    return "•••" if name.blank? || domain.blank?

    "#{name[0]}•••@#{domain}"
  end

  # Second line under a name in the registers: the email for an admin, the member number otherwise.
  def contact_or_member_number(person, blank:)
    return person.email.presence || blank if contact_details_visible?

    person.member_number.presence || "—"
  end
end
