# frozen_string_literal: true

module Admin
  class MembershipTypesController < BaseController
    before_action :set_membership_type, only: %i[show edit update destroy change_price archive unarchive]
    before_action :set_breadcrumbs
    require_permission "pricing.manage", only: %i[new create edit update destroy change_price archive unarchive]

    # Anciennes listes : tout est sur la page « Tarifs ».
    def index
      redirect_to admin_hubs_memberships_path
    end

    def show
      @memberships = @membership_type.memberships.includes(:person).order(created_at: :desc).limit(10)
      add_breadcrumb I18n.t("breadcrumbs.admin.membership_types.type_named", name: @membership_type.name), nil
    end

    def new
      @membership_type = MembershipType.new(
        membership_category: MembershipCategory.find_by(id: params[:membership_category_id]), rate: Rate.for_key(:standard)
      )
      add_breadcrumb I18n.t("breadcrumbs.admin.membership_types.new_type"), nil
    end

    def edit
      add_breadcrumb I18n.t("breadcrumbs.admin.membership_types.edit_named", name: @membership_type.name), nil
    end

    def create
      @membership_type = MembershipType.new(membership_type_params.merge(effective_from: Date.current, created_by_user: Current.user))
      @membership_type.name_from_catalogue

      if @membership_type.save(context: :catalogue)
        respond_to do |format|
          format.html { redirect_to admin_hubs_memberships_path, notice: t(".html_notice") }
          format.turbo_stream { redirect_to admin_hubs_memberships_path, notice: t(".turbo_notice") }
        end
      else
        flash.now[:alert] = @membership_type.errors.full_messages.to_sentence
        render :new, status: :unprocessable_content
      end
    end

    # Édition classique : jamais le prix, la version ou effective_from — ces
    # champs identifient la ligne pour l'historique/la compta, ils passent
    # uniquement par #change_price (create_price_change!). Voir docs/architecture/models.md §4.3.
    def update
      if @membership_type.update(membership_type_update_params)
        respond_to do |format|
          format.html { redirect_to admin_hubs_memberships_path, notice: t(".html_notice") }
          format.turbo_stream { redirect_to admin_hubs_memberships_path, notice: t(".turbo_notice") }
        end
      else
        flash.now[:alert] = @membership_type.errors.full_messages.to_sentence
        render :edit, status: :unprocessable_content
      end
    end

    def change_price
      new_price_cents = Priceable.euros_to_cents(params[:price])

      @membership_type.create_price_change!(new_price_cents, reason: params[:reason], user: Current.user)
      redirect_to admin_hubs_memberships_path, notice: t(".success")
    rescue ActiveRecord::RecordInvalid => e
      redirect_to edit_admin_membership_type_path(@membership_type), alert: t(".failure", message: e.message)
    end

    def archive
      @membership_type.archive!(user: Current.user)
      redirect_to admin_hubs_memberships_path, notice: t(".success")
    rescue ActiveRecord::RecordInvalid => e
      redirect_to admin_hubs_memberships_path, alert: t(".failure", message: e.message)
    end

    def unarchive
      @membership_type.unarchive!(user: Current.user)
      redirect_to admin_hubs_memberships_path, notice: t(".success")
    rescue ActiveRecord::RecordInvalid => e
      redirect_to admin_hubs_memberships_path, alert: t(".failure", message: e.message)
    end

    def destroy
      if @membership_type.destroy
        redirect_to admin_hubs_memberships_path, notice: t(".destroyed")
      else
        redirect_to admin_hubs_memberships_path, alert: @membership_type.errors.full_messages.to_sentence
      end
    end

    private

    def set_membership_type
      @membership_type = MembershipType.find(params.expect(:id))
    end

    def set_breadcrumbs
      add_breadcrumb I18n.t("breadcrumbs.admin.common.dashboard"), admin_dashboard_index_path
      add_breadcrumb I18n.t("admin.hubs.memberships.title"), admin_hubs_memberships_path
    end

    def membership_type_params
      params.expect(membership_type: %i[membership_category_id rate_id price_euros])
    end

    # Édition classique : nom/description seulement. La catégorie et le tarif
    # définissent ce que signifie ce type pour les Membership déjà achetées —
    # les changer en place réinterpréterait silencieusement un achat passé.
    # Prix : #change_price.
    def membership_type_update_params
      params.expect(membership_type: %i[name description])
    end
  end
end
