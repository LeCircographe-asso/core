# frozen_string_literal: true

module Admin
  # « Points de repère » de la page À propos. Pas d'ordre manuel : ils sont classés par année.
  class MilestonesController < BaseController
    before_action :set_breadcrumbs
    require_permission "milestones.manage"
    before_action :set_milestone, only: %i[edit update destroy]

    def index
      @milestones = Milestone.latest_first.with_attached_photo
      add_breadcrumb I18n.t("breadcrumbs.admin.milestones.index"), nil
    end

    def new
      @milestone = Milestone.new
    end

    def create
      @milestone = Milestone.new(milestone_params)
      if @milestone.save
        redirect_to admin_milestones_path, notice: t(".created")
      else
        render :new, status: :unprocessable_content
      end
    end

    def edit; end

    def update
      if @milestone.update(milestone_params)
        redirect_to admin_milestones_path, notice: t(".updated")
      else
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      @milestone.destroy!
      redirect_to admin_milestones_path, notice: t(".destroyed"), status: :see_other
    end

    private

    def set_breadcrumbs
      add_breadcrumb I18n.t("breadcrumbs.admin.common.dashboard"), admin_dashboard_index_path
    end

    def set_milestone
      @milestone = Milestone.find(params.expect(:id))
    end

    def milestone_params
      params.expect(milestone: [ :year, :title, :body, :photo, :remove_photo, :visible ])
    end
  end
end
