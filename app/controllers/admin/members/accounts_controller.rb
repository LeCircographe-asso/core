# frozen_string_literal: true

module Admin
  module Members
    # Compte web d'un membre : email de connexion. Admin/super_admin de rang supérieur uniquement
    # (User#can_manage_account_of?) ; le rôle a son propre contrôleur (RolesController).
    class AccountsController < BaseController
      require_permission "accounts.manage"
      before_action :set_person_and_user
      before_action :require_account_management
      before_action :set_breadcrumbs, only: :edit

      def edit; end

      def update
        result = UserManagement::LoginEmailChanger.new(
          user_id: @user.id,
          email_address: account_params[:email_address],
          changed_by_id: Current.user.id
        ).call

        if result.success?
          redirect_to admin_member_path(@person), notice: result.message, status: :see_other
        else
          set_breadcrumbs
          flash.now[:alert] = result.message
          render :edit, status: :unprocessable_content
        end
      end

      private

      def set_person_and_user
        @person = Person.find(params.expect(:member_id))
        @user = @person.user
        return if @user

        redirect_to admin_member_path(@person), alert: t("admin.roles.no_web_account"), status: :see_other
      end

      def require_account_management
        return if Current.user.can_manage_account_of?(@user)

        redirect_to admin_member_path(@person), alert: t("admin.base.unauthorized_alert"), status: :see_other
      end

      def set_breadcrumbs
        add_breadcrumb t("breadcrumbs.admin.common.dashboard"), admin_dashboard_index_path
        add_person_context_breadcrumbs(@person, t("admin.members.accounts.edit.title"))
      end

      def account_params
        params.expect(account: [ :email_address ])
      end
    end
  end
end
