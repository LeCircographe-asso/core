# frozen_string_literal: true

module Admin
  class BlogsController < BaseController
    require_permission "blog.manage", only: %i[new create edit update destroy]
    before_action :set_blog, only: %i[show edit update destroy]
    before_action :set_form_breadcrumbs, only: %i[new create edit update]

    def index
      add_breadcrumb t(".title"), nil
      # Brouillons d'abord, puis les articles publiés du plus récent au plus ancien.
      @blogs = Blog.order(Arel.sql("published_at IS NOT NULL"), published_at: :desc, id: :desc)
    end

    def show
      add_breadcrumb t("admin.blogs.index.title"), admin_blogs_path
      add_breadcrumb @blog.title, nil
    end

    def new
      @blog = Blog.new
    end

    # Article tags: decision of 2026-12-22, off the screens until someone needs them. The tables and
    # the models stay (Tag, BlogTag), and an article keeps the tags it has.
    def edit; end

    def create
      @blog = Blog.new(blog_params)

      if @blog.save
        redirect_to admin_blog_path(@blog), notice: t(".created")
      else
        flash.now[:alert] = @blog.errors.full_messages.to_sentence
        render :new, status: :unprocessable_content
      end
    end

    def update
      if @blog.update(blog_params)
        redirect_to admin_blogs_path, notice: t(".updated")
      else
        flash.now[:alert] = @blog.errors.full_messages.to_sentence
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      if @blog.destroy
        redirect_to admin_blogs_path, status: :see_other, notice: t(".destroyed")
      else
        redirect_to admin_blogs_path, alert: @blog.errors.full_messages.to_sentence
      end
    end

    private

    def set_form_breadcrumbs
      add_breadcrumb t("admin.blogs.index.title"), admin_blogs_path
      add_breadcrumb @blog.title, admin_blog_path(@blog) if @blog
      add_breadcrumb @blog ? t("breadcrumbs.admin.common.edit") : t("admin.blogs.new.title"), nil
    end

    def set_blog
      @blog = Blog.find_by_param!(params.expect(:id))
    end

    def blog_params
      params.expect(blog: %i[title content status cover_image])
    end
  end
end
