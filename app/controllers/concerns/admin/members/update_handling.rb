# frozen_string_literal: true

module Admin
  module Members
    # Mise à jour de la fiche (Person) depuis l'administration. Le compte web (email de connexion,
    # rôle) a ses propres contrôleurs : Admin::Members::RolesController, et l'email côté Mon espace.
    module UpdateHandling
      extend ActiveSupport::Concern

      private

      def handle_person_update
        result = build_person_update_result(@person)

        if result.success?
          redirect_to admin_member_path(result.person || @person), notice: t(".person_saved_notice")
        else
          flash.now[:alert] = result.message
          render :edit_person, status: :unprocessable_content
        end
      end

      def build_person_update_result(person)
        person_attributes = person_params.to_h.deep_symbolize_keys
        newsletter_flag = ActiveModel::Type::Boolean.new.cast(person_attributes.delete(:newsletter_subscribed))

        People::Register.new(
          person_params: person_attributes.merge(allow_blank_attributes: true),
          existing_person: person,
          newsletter_subscribed: newsletter_flag,
          newsletter_source: "admin",
          create_user_account: false,
          create_membership: false
        ).call
      end
    end
  end
end
