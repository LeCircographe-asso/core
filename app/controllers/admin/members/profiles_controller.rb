# frozen_string_literal: true

module Admin
  module Members
    # Fiche d'un membre (Person) : identité, coordonnées, informations personnelles.
    # Ouverte aux bénévoles (accueil). Le compte web a ses propres contrôleurs (rôle : RolesController).
    class ProfilesController < BaseController
      PERMITTED_ATTRIBUTES = %i[
        first_name last_name email phone address zip_code town country birth_date
        emergency_contact_name emergency_contact_phone notes newsletter_subscribed
        occupation specialty get_involved image_rights is_minor reduced_rate_eligible reduced_rate_reason reduced_rate_proof
      ].freeze

      require_permission "members.edit_profile"
      before_action :set_person
      before_action :set_breadcrumbs

      def edit; end

      def update
        attributes = profile_params
        result = People::Register.new(
          person_params: attributes.except(:newsletter_subscribed).merge(allow_blank_attributes: true),
          existing_person: @person,
          newsletter_subscribed: ActiveModel::Type::Boolean.new.cast(attributes[:newsletter_subscribed]),
          newsletter_source: "admin"
        ).call

        if result.success?
          redirect_to admin_member_path(@person), notice: t(".saved_notice"), status: :see_other
        else
          flash.now[:alert] = result.message
          render :edit, status: :unprocessable_content
        end
      end

      private

      def set_person
        @person = Person.find(params.expect(:member_id))
      end

      def set_breadcrumbs
        add_breadcrumb t("breadcrumbs.admin.common.dashboard"), admin_dashboard_index_path
        add_person_context_breadcrumbs(@person, t("breadcrumbs.admin.common.edit"))
      end

      def profile_params
        params.expect(person: PERMITTED_ATTRIBUTES).to_h.symbolize_keys
      end
    end
  end
end
