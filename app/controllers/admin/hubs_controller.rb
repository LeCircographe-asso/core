# frozen_string_literal: true

module Admin
  class HubsController < BaseController
    require_permission "pricing.manage", only: :memberships
    require_permission "site_pages.manage", only: :pages

    def memberships; end

    def pages; end
  end
end
