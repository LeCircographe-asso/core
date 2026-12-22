# frozen_string_literal: true

module BreadcrumbsHelper
  def breadcrumbs
    @breadcrumbs ||= []
  end

  def add_breadcrumb(text, path = nil)
    breadcrumbs << [ text, path ]
  end

  # Browser tab: the view's own title, else the last breadcrumb (admin pages), else the site's.
  def page_title
    content_for(:title) || breadcrumbs.last&.first.presence || t("layouts.application.title")
  end
end
