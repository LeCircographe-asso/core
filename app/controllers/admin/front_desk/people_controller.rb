# frozen_string_literal: true

module Admin
  module FrontDesk
    # Recherche (Turbo Frame), ligne de panier d'une personne (fragment HTML ajouté par Stimulus)
    # et fiche rapide créée au comptoir, ajoutée directement au panier.
    class PeopleController < BaseController
      include FrontDeskVisit

      require_permission "sales.record"
      require_permission "members.create", only: %i[new create]

      RESULTS_LIMIT = 10

      # Une personne de plus que la limite : on sait ainsi s'il faut préciser la recherche.
      def index
        @query = params[:q].to_s.strip
        found = PersonNameSearch.call(query: @query, exclude_ids: params[:exclude_ids], limit: RESULTS_LIMIT + 1)
                                .merge(Person.active)
                                .includes(memberships: { membership_type: :membership_category }).to_a
        @people = found.first(RESULTS_LIMIT)
        @more_results = found.size > RESULTS_LIMIT
      end

      def show
        render CartRowComponent.new(person: Person.active.find(params.expect(:id)), visit: visit), layout: false
      end

      def new
        payer = Person.active.find_by(id: params[:payer_id]) if params[:payer_id].present?
        @form = QuickPersonForm.prefilled(query: params[:q], payer: payer)
      end

      # Fiche créée : elle rejoint directement le panier (turbo stream), sinon le formulaire revient avec ses erreurs.
      def create
        @form = QuickPersonForm.new(quick_person_params)
        return render(:new, status: :unprocessable_content) unless @form.save

        People::AccountInviter.new(person: @form.person, invited_by: Current.user).call if @form.invite_account?
        respond_to(&:turbo_stream)
      end

      private

      def quick_person_params
        params.expect(quick_person: %i[first_name last_name birth_date is_minor email phone emergency_contact_name
                                             emergency_contact_phone invite_account confirm_namesake])
      end
    end
  end
end
