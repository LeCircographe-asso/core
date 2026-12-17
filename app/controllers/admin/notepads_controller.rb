# frozen_string_literal: true

module Admin
  class NotepadsController < BaseController
    require_permission "notepad.write", only: :update

    def edit
      @notepad = Notepad.current.body
      add_breadcrumb t(".breadcrumb_modify"), nil
    end

    def update
      Notepad.current.update!(body: params[:notepad].to_s, updated_by: Current.user)
      redirect_to admin_dashboard_index_path, notice: t(".updated")
    end
  end
end
