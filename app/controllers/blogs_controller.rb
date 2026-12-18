# frozen_string_literal: true

class BlogsController < ApplicationController
  skip_before_action :require_authentication, only: %i[latest index show]
  before_action :ensure_blog_enabled
  before_action :set_blog, only: %i[show]

  def index
    @blogs = Blog.published.latest_first
  end

  def latest
    @blogs = Blog.published.latest_first.limit(6)
    frame_id = request.headers["Turbo-Frame"].presence
    respond_to do |format|
      format.html do
        if turbo_frame_request?
          render partial: "shared/turbo_frame_wrapper",
                 locals: {
                   frame_id: frame_id || "blogs_latest",
                   partial_path: "pages/news/blog_grid",
                   partial_locals: { blogs: @blogs }
                 }
        else
          render partial: "pages/news/blog_grid", locals: { blogs: @blogs }
        end
      end
    end
  end

  def show
    return redirect_to(blog_path(@blog), status: :moved_permanently) if @blog.readable_param_differs?(params[:id])

    @tags = @blog.tags
  end

  private

  # Switched off, the articles are kept but answer 404 like a page that does not exist.
  def ensure_blog_enabled
    raise ActiveRecord::RecordNotFound unless FeatureFlag.enabled?(:blog)
  end

  # Use callbacks to share common setup or constraints between actions.
  def set_blog
    @blog = Blog.find_by_param!(params.expect(:id))
    raise ActiveRecord::RecordNotFound if @blog.draft? && !current_user&.can_access_admin_zone?
  end

  # Only allow a list of trusted parameters through.
  def blog_params
    params.expect(blog: %i[title content])
  end
end
