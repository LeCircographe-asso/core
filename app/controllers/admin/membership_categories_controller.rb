# frozen_string_literal: true

module Admin
  # Les adhésions du catalogue (Basique, Cirque…). Leurs prix : MembershipTypesController.
  class MembershipCategoriesController < BaseController
    require_permission "pricing.manage"
    before_action :set_membership_category, only: %i[edit update destroy]
    before_action :set_breadcrumbs

    def new
      @membership_category = MembershipCategory.new(rank: 5)
    end

    def edit; end

    def create
      @membership_category = MembershipCategory.new(membership_category_params)
      return render :new, status: :unprocessable_content unless @membership_category.save

      # Sans prix, elle n'est pas encore en vente : c'est l'étape d'après.
      redirect_to new_admin_membership_type_path(membership_category_id: @membership_category.id), notice: t(".success")
    end

    def update
      return render :edit, status: :unprocessable_content unless @membership_category.update(membership_category_params)

      redirect_to admin_hubs_memberships_path, notice: t(".success")
    end

    def destroy
      if @membership_category.destroy
        redirect_to admin_hubs_memberships_path, notice: t(".success")
      else
        redirect_to edit_admin_membership_category_path(@membership_category), alert: @membership_category.errors.full_messages.to_sentence
      end
    end

    private

    def set_membership_category
      @membership_category = MembershipCategory.find(params.expect(:id))
    end

    def set_breadcrumbs
      add_breadcrumb t("admin.hubs.memberships.title"), admin_hubs_memberships_path
      add_breadcrumb @membership_category&.name || t("admin.membership_categories.new.title"), nil
    end

    def membership_category_params
      params.expect(membership_category: %i[name description training_access sold_at_events rank])
    end
  end
end
