# frozen_string_literal: true

module Admin
  # Les tarifs (Plein, Réduit, Famille…), communs aux adhésions et aux cotisations.
  class RatesController < BaseController
    require_permission "pricing.manage"
    before_action :set_rate, only: %i[edit update destroy]
    before_action :set_breadcrumbs

    def new
      @rate = Rate.new(rank: 20)
    end

    def edit; end

    def create
      @rate = Rate.new(rate_params)
      return render :new, status: :unprocessable_content unless @rate.save

      redirect_to admin_hubs_memberships_path, notice: t(".success")
    end

    def update
      return render :edit, status: :unprocessable_content unless @rate.update(rate_params)

      redirect_to admin_hubs_memberships_path, notice: t(".success")
    end

    def destroy
      if @rate.destroy
        redirect_to admin_hubs_memberships_path, notice: t(".success")
      else
        redirect_to edit_admin_rate_path(@rate), alert: @rate.errors.full_messages.to_sentence
      end
    end

    private

    def set_rate
      @rate = Rate.find(params.expect(:id))
    end

    def set_breadcrumbs
      add_breadcrumb t("admin.hubs.memberships.title"), admin_hubs_memberships_path
      add_breadcrumb @rate&.name || t("admin.rates.new.title"), nil
    end

    def rate_params
      params.expect(rate: %i[name requires_reason rank])
    end
  end
end
