# frozen_string_literal: true

module Admin
  module Members
    class RolesController < BaseController
      require_permission "roles.assign"
      before_action :set_person

      def update
        user = @person.user
        system_role = params.expect(role: [ :system_role ])[:system_role]
        result = if user
          Accounts::RoleChanger.new(user_id: user.id, system_role: system_role, changed_by_id: Current.user.id).call
        else
          # No account yet: choosing a role opens one (Accounts::TeamAccountOpener).
          Accounts::TeamAccountOpener.new(person: @person, system_role: system_role, opened_by: Current.user).call
        end

        flash_key = result.success? ? :notice : :alert
        redirect_back_or_to admin_member_path(@person), flash_key => result.message, status: :see_other
      end

      private

      def set_person
        @person = Person.find(params.expect(:member_id))
      end
    end
  end
end
