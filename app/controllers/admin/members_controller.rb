# frozen_string_literal: true

module Admin
  class MembersController < BaseController
    include Admin::Members::ParameterHandling
    require_permission "members.archive", only: :destroy
    require_permission "accounts.invite", only: :invite_account
    require_permission "members.restore", only: :restore
    before_action :set_person, only: %i[show destroy invite_account]
    before_action :set_breadcrumbs
    before_action :check_deletion_permissions, only: [ :destroy ]

    def index
      people_scope = Admin::Members::IndexQuery.new(params).call

      items_per_page = params[:items]&.to_i || 15
      @pagy, @people = pagy(people_scope, items: items_per_page)

      statistics_service = Admin::DashboardStatisticsService.new(base_people: people_scope)
      statistics = statistics_service.call
      @total_people = statistics[:total_people]
      @people_with_user = statistics[:people_with_user]
      @people_without_user = statistics[:people_without_user]
      @new_users_yesterday = statistics[:new_users_yesterday]
      @basic_memberships = statistics[:basic_memberships]
      @circus_memberships = statistics[:circus_memberships]
      @active_memberships = statistics[:active_memberships]
      @users_this_month = statistics[:users_this_month]

      add_breadcrumb I18n.t("breadcrumbs.admin.members.members_list"), nil
    end

    def show
      @user = @person.user
      @is_person_without_user = @user.nil?
      @recent_payments = load_recent_payments(@person)
      add_breadcrumb I18n.t("breadcrumbs.admin.members.members_list"), admin_members_path
      add_breadcrumb @person.full_name, nil
    end

    def new
      @member_creation_form = Admin::MemberCreationForm.new
      @person_preview = Person.new

      if params[:person_id].present?
        @person = Person.active.find(params.expect(:person_id))
        @member_creation_form.person_id = @person.id
        @member_creation_form.email_address = @person.email
        add_breadcrumb I18n.t("breadcrumbs.admin.members.members_list"), admin_members_path
        add_breadcrumb @person.full_name, admin_member_path(@person)
        add_breadcrumb I18n.t("breadcrumbs.admin.members.create_web_account"), nil
      else
        add_breadcrumb I18n.t("breadcrumbs.admin.members.members_list"), admin_members_path
        add_breadcrumb I18n.t("breadcrumbs.admin.members.new_member"), nil
      end
    end

    def create
      form = Admin::MemberCreationForm.new(member_creation_params)
      result = form.call

      if result.success?
        redirect_to admin_member_path(result.person), notice: result.message
      else
        @member_creation_form = form
        @person_preview = build_person_preview(form)
        flash.now[:alert] = result.message
        render :new, status: :unprocessable_content
      end
    end

    def destroy
      deleter = UserManagement::UserDeleter.new(
        person_id: @person.id,
        deleted_by_id: current_user.id,
        reason: "Suppression via interface admin"
      )
      result = deleter.call

      respond_to do |format|
        if result.success?
          format.html { redirect_to admin_members_path, status: :see_other, notice: t(".person_deleted_notice") }
          format.json { head :no_content }
        else
          format.html { redirect_to admin_members_path, status: :see_other, alert: t(".destruction_failed_alert_html", message: result.message) }
          format.json { head :unprocessable_content }
        end
      end
    end

    # La personne crée elle-même son compte (mot de passe + consentement) depuis le lien reçu.
    def invite_account
      result = People::AccountInviter.new(person: @person, invited_by: Current.user).call
      flash[result.success? ? :notice : :alert] = result.message
      redirect_to admin_member_path(@person), status: :see_other
    end

    def restore
      @person = Person.find(params.expect(:id))
      @user = User.unscoped.find_by!(person_id: @person.id)

      if @user.update(deleted: false, deleted_at: nil)
        redirect_to admin_members_path, notice: t(".restored_notice")
      else
        redirect_to admin_members_path, alert: t(".restore_failed_alert")
      end
    end

    private

    def set_person
      @person = Person.find(params.expect(:id))
    rescue ActiveRecord::RecordNotFound
      redirect_to admin_members_path, alert: t(".person_not_found_alert")
    end

    def set_breadcrumbs
      add_breadcrumb I18n.t("breadcrumbs.admin.common.dashboard"), admin_dashboard_index_path
    end

    def check_deletion_permissions
      user = @person&.user
      return if user.nil?
      return if current_user.has_higher_permissions?(user)

      redirect_to admin_members_path, alert: I18n.t("admin.members.check_deletion_permissions.higher_privileges")
    end


    # Reconstruit un Person non persisté à partir des valeurs soumises, pour
    # réafficher le formulaire "nouvel adhérent" sans perdre la saisie en cas d'échec.
    def build_person_preview(source)
      Person.new(
        first_name: source.first_name,
        last_name: source.last_name,
        email: source.email,
        phone: source.phone,
        address: source.address,
        birth_date: source.birth_date,
        emergency_contact_name: source.emergency_contact_name,
        emergency_contact_phone: source.emergency_contact_phone,
        specialty: source.specialty,
        get_involved: source.get_involved,
        image_rights: source.image_rights,
        reduced_rate_eligible: source.reduced_rate_eligible,
        reduced_rate_reason: source.reduced_rate_reason,
        reduced_rate_proof: source.reduced_rate_proof
      )
    end

    def load_recent_payments(person)
      return [] unless person

      PaymentQuery.with_person_and_recorded_by
                  .merge(PaymentQuery.visible_to(person))
                  .order(created_at: :desc)
                  .limit(10)
    end
  end
end
