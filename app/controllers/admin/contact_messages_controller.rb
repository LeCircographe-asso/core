# frozen_string_literal: true

module Admin
  # Boîte de réception du formulaire de contact (lot 2, C1) : lecture et « traité ».
  class ContactMessagesController < BaseController
    require_permission "contact_messages.manage"
    require_permission "stored_data.delete", only: :destroy
    before_action :set_breadcrumbs

    def index
      @status = params[:status] == "all" ? "all" : "pending"
      scope = ContactMessage.recent.includes(:person, :room_booking)
      scope = scope.to_handle if @status == "pending"
      @pagy, @contact_messages = pagy(scope)
      add_breadcrumb t(".title"), nil
    end

    def show
      @contact_message = ContactMessage.find(params.expect(:id))
      add_breadcrumb t("admin.contact_messages.index.title"), admin_contact_messages_path
      add_breadcrumb @contact_message.name, nil
    end

    def handle
      contact_message = ContactMessage.find(params.expect(:id))
      contact_message.mark_handled!(by: Current.user)
      redirect_to admin_contact_messages_path, notice: t(".success"), status: :see_other
    end

    def destroy
      DataRetention.delete!(ContactMessage.find(params.expect(:id)), by: Current.user)
      redirect_to admin_contact_messages_path(status: "all"), notice: t("admin.stored_data.deleted"), status: :see_other
    end

    private

    def set_breadcrumbs
      add_breadcrumb t("breadcrumbs.admin.common.dashboard"), admin_dashboard_index_path
    end
  end
end
