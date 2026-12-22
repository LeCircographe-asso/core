# frozen_string_literal: true

module Admin
  # The WhatsApp group link shown on the site. The QR code is drawn from it (WhatsappQrHelper):
  # when the group's invitation changes, pasting the new link here is enough.
  class WhatsappLinksController < BaseController
    require_permission "site_pages.manage"

    def edit
      @url = AssociationProfile.social(:whatsapp)
      add_breadcrumb t(".title"), nil
    end

    def update
      SiteSetting.set!(:whatsapp_url, params[:whatsapp_url], by: Current.user)
      redirect_to edit_admin_whatsapp_link_path, notice: t(".updated"), status: :see_other
    rescue ActiveRecord::RecordInvalid
      @url = params[:whatsapp_url].to_s
      flash.now[:alert] = t(".invalid")
      add_breadcrumb t("admin.whatsapp_links.edit.title"), nil
      render :edit, status: :unprocessable_content
    end
  end
end
