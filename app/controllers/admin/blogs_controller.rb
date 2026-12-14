# frozen_string_literal: true

module Admin
  class BlogsController < BaseController
    require_permission "blog.manage", only: %i[new create edit update destroy]
    before_action :set_blog, only: %i[show edit update destroy]

    def index
      @blogs = Blog.all
    end

    def show
      @tags = @blog.tags
    end

    def new
      @blog = Blog.new
      @tags = Tag.all
    end

    def edit
      @tags = Tag.all
    end

    def create
      @blog = Blog.new(blog_params)
      @blog.tag_ids = Array(params.dig(:blog, :tag_ids)).compact_blank

      if @blog.save
        redirect_to admin_blog_path(@blog), notice: t(".created")
      else
        @tags = Tag.all
        flash.now[:alert] = @blog.errors.full_messages.to_sentence
        render :new, status: :unprocessable_content
      end
    end

    def update
      @blog.assign_attributes(blog_params)
      @blog.tag_ids = Array(params.dig(:blog, :tag_ids)).compact_blank

      if @blog.save
        redirect_to admin_blogs_path, notice: t(".updated")
      else
        @tags = Tag.all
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

    def set_blog
      @blog = Blog.find(params.expect(:id))
    end

    def blog_params
      params.expect(blog: %i[title content])
    end
  end
end
