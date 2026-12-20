# frozen_string_literal: true

module Admin
  # Forfaits de groupe. Comme les autres prix : seul le nom se modifie, le prix change par version.
  class GroupOffersController < BaseController
    require_permission "pricing.manage", except: :show
    before_action :set_group_offer, except: %i[new create]
    before_action :set_breadcrumbs, only: %i[new create edit update]

    # Tout est sur la page « Tarifs » ; l'historique y mène ici.
    def show
      redirect_to current_user.can?("pricing.manage") ? edit_admin_group_offer_path(@group_offer) : admin_hubs_memberships_path
    end

    def new
      @group_offer = GroupOffer.new(membership_category: MembershipCategory.for_key(:circus))
    end

    def edit; end

    def create
      @group_offer = GroupOffer.new(new_group_offer_params.merge(effective_from: Date.current, created_by_user: Current.user))
      @group_offer.continue_archived_versions
      return render :new, status: :unprocessable_content unless @group_offer.save

      redirect_to admin_hubs_memberships_path, notice: t(".success")
    end

    def update
      return render :edit, status: :unprocessable_content unless @group_offer.update(params.expect(group_offer: %i[name]))

      redirect_to admin_hubs_memberships_path, notice: t(".success")
    end

    def destroy
      if @group_offer.destroy
        redirect_to admin_hubs_memberships_path, notice: t(".success")
      else
        redirect_to edit_admin_group_offer_path(@group_offer), alert: @group_offer.errors.full_messages.to_sentence
      end
    end

    def change_price
      @group_offer.create_price_change!(Priceable.euros_to_cents(params[:price]), reason: params[:reason], user: Current.user)
      redirect_to admin_hubs_memberships_path, notice: t(".success")
    rescue ActiveRecord::RecordInvalid => e
      redirect_to edit_admin_group_offer_path(@group_offer), alert: e.record.errors.full_messages.to_sentence
    end

    def archive
      @group_offer.archive!(user: Current.user)
      redirect_to admin_hubs_memberships_path, notice: t(".success")
    end

    def unarchive
      @group_offer.unarchive!(user: Current.user)
      redirect_to admin_hubs_memberships_path, notice: t(".success")
    rescue ActiveRecord::RecordInvalid => e
      redirect_to admin_hubs_memberships_path, alert: e.record.errors.full_messages.to_sentence
    end

    private

    def set_group_offer
      @group_offer = GroupOffer.find(params.expect(:id))
    end

    def set_breadcrumbs
      add_breadcrumb t("admin.hubs.memberships.title"), admin_hubs_memberships_path
      add_breadcrumb @group_offer&.name || t("admin.group_offers.new.title"), nil
    end

    def new_group_offer_params
      params.expect(group_offer: %i[name membership_category_id people_count price_euros])
    end
  end
end
