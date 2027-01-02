# frozen_string_literal: true

# /sitemap.xml: the pages Google may index (config.x.seo_indexable_actions and
# seo_indexable_pages), nothing else. Published events, albums and articles only.
class SitemapsController < ApplicationController
  allow_unauthenticated_access
  skip_consent_check
  skip_before_action :set_robots_header # a file for search engines, not a page to keep out of the results

  def show
    @pages = [ root_url ] + Rails.application.config.x.seo_indexable_pages.map { page_url(it) }
    @events = Event.published.order(date: :desc)
    @albums = GalleryAlbum.published.ordered
    @blogs = FeatureFlag.enabled?(:blog) ? Blog.published.latest_first : Blog.none
  end

  private

  # Named route of each page id (PUBLIC_PAGES / PAGE_ID_TO_ROUTE in config/routes.rb).
  def page_url(page_id)
    public_send("#{PAGE_ID_TO_ROUTE.fetch(page_id)}_url")
  end
end
