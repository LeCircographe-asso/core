# frozen_string_literal: true

module Admin
  class MemberNumbersController < Admin::BaseController
    # The services check it too; here the form is refused before it is shown.
    require_permission "member_numbers.edit"
    before_action :set_person, only: %i[suggest change]

    # POST /admin/member_numbers/suggest
    def suggest
      suggester = MemberNumbers::Suggester.new(
        membership_type: params[:membership_type] || "BASIQUE"
      )

      result = suggester.call

      if result.success?
        render json: {
          success: true,
          suggested_number: result.suggested_number,
          membership_type: result.membership_type
        }
      else
        render json: {
          success: false,
          error: result.message
        }, status: :unprocessable_content
      end
    end

    # PATCH /admin/member_numbers/:id/change
    def change
      changer = MemberNumbers::Changer.new(
        person_id: @person.id,
        new_member_number: params[:member_number],
        new_membership_type: params[:new_membership_type],
        change_notes: params[:change_notes],
        changed_by_id: Current.user.id
      )

      result = changer.call

      if result.success?
        render json: {
          success: true,
          message: result.message,
          old_number: result.old_number,
          new_number: result.new_number
        }
      else
        render json: {
          success: false,
          error: result.message
        }, status: :unprocessable_content
      end
    end

    private

    def set_person
      @person = Person.find(params.expect(:id)) if params[:id]
    end
  end
end
