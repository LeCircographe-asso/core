# frozen_string_literal: true

module Admin
  class MembershipsController < BaseController
    # Corrections de l'adhésion en cours. Les ventes se font à l'accueil (FrontDesk::Checkout).
    # The services check it too; here the form is refused before it is shown.
    require_permission "memberships.correct"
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

      return render_refused(result.message) unless result.success?

      render_done(result.new_member_number ? t(".success_new_number", number: result.new_member_number) : t(".success"))
    end

    def destroy
      result = People::MembershipDeactivator.new(
        membership_id: @membership.id,
        deactivated_by_id: Current.user.id,
        reason: "Désactivation via interface admin"
      ).call

      result.success? ? render_done(t(".deactivated")) : render_refused(result.message)
    end

    private

    # Reloads the page where it is (the open tab is in its address), header and history included.
    def render_done(message)
      flash[:notice] = message
      respond_to do |format|
        format.turbo_stream { render turbo_stream: turbo_stream.refresh(request_id: nil) }
        format.html { redirect_to admin_member_path(@person), status: :see_other }
      end
    end

    # Keeps the modal open, with what was typed.
    def render_refused(message)
      respond_to do |format|
        format.turbo_stream do
          values = params.key?(:membership) ? membership_params.to_h : {}
          form = Members::MembershipCorrectionComponent.new(person: @person, membership: @membership.reload, error: message, values: values)
          render turbo_stream: turbo_stream.update(Members::MembershipCorrectionComponent::CONTENT_ID, form), status: :unprocessable_content
        end
        format.html { redirect_to admin_member_path(@person), alert: message, status: :see_other }
      end
    end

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
