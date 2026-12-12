# frozen_string_literal: true

module Admin
  class MembershipsController < BaseController
    # Corrections de l'adhésion en cours. Les ventes se font à l'accueil (FrontDesk::Checkout).
    before_action :set_person
    before_action :set_current_membership

    def update
      result = People::MembershipUpdater.new(
        membership_id: @membership.id,
        membership_type_id: membership_params[:membership_type_id],
        started_at: membership_params[:started_at],
        ended_at: membership_params[:ended_at],
        updated_by_id: Current.user.id
      ).call

      if result.success?
        redirect_to admin_member_path(@person), notice: t(".success")
      else
        redirect_to admin_member_path(@person), alert: result.message, status: :see_other
      end
    end

    def destroy
      result = People::MembershipDeactivator.new(
        membership_id: @membership.id,
        deactivated_by_id: Current.user.id,
        reason: "Désactivation via interface admin"
      ).call

      if result.success?
        redirect_to admin_member_path(@person), notice: t(".deactivated"), status: :see_other
      else
        redirect_to admin_member_path(@person), alert: result.message, status: :see_other
      end
    end

    private

    def set_person
      @person = Person.find(params.expect(:member_id))
    end

    def set_current_membership
      @membership = @person.current_membership
      return if @membership

      redirect_to admin_member_path(@person), alert: t("admin.memberships.no_current_membership_alert"), status: :see_other
    end

    def membership_params
      params.expect(membership: %i[membership_type_id started_at ended_at])
    end
  end
end
