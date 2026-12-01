# frozen_string_literal: true

module Admin
  module FrontDesk
    # Recherche (Turbo Frame) et ligne de panier d'une personne (fragment HTML ajouté par Stimulus).
    class PeopleController < BaseController
      require_permission "sales.record"

      def index
        @query = params[:q].to_s.strip
        @people = PersonNameSearch.call(query: @query, exclude_ids: params[:exclude_ids])
                                  .merge(Person.active)
                                  .includes(memberships: :membership_type)
      end

      def show
        render CartRowComponent.new(person: Person.active.find(params.expect(:id)), can_offer: current_user.can?("items.offer")),
               layout: false
      end
    end
  end
end
