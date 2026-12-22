# frozen_string_literal: true

module Admin
  module Members
    # A volunteer sees a member's contact details on request only (decision of 2026-12-23):
    # one click shows them on that member page, once, and the click is written to the journal.
    class ContactRevealsController < BaseController
      def create
        person = Person.find(params.expect(:member_id))
        ActiveSupport::Notifications.instrument("member.contact_revealed", actor_id: Current.user.id, person_id: person.id)
        flash[:contact_revealed_for] = person.id
        redirect_to admin_member_path(person), status: :see_other
      end
    end
  end
end
