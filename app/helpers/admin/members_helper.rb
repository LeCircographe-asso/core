# frozen_string_literal: true

module Admin
  module MembersHelper
    # Formatage du nom avec fallback
    def display_name(person)
      person.full_name.presence || content_tag(:span, "Non renseigné", class: "text-gray-400 italic")
    end

    # Formatage de l'email avec fallback
    def display_email(person)
      if person.user&.email_address.present?
        person.user.email_address
      elsif person.email.present?
        content_tag :span, person.email, class: "text-gray-600"
      else
        content_tag :span, "Pas d'email", class: "text-gray-400 italic"
      end
    end

    # Formatage du téléphone avec fallback
    def display_phone(person)
      if person.phone.present?
        format_phone_number(person.phone)
      else
        content_tag :span, "Non renseigné", class: "text-gray-400 italic"
      end
    end

    # Affichage du numéro d'adhérent avec historique
    def member_number_display(person)
      if person.member_number.present?
        # Numéro actuel avec badge
        current_number = content_tag :span,
                                     class: "member-number-current px-2 inline-flex text-xs leading-5 font-semibold rounded-full bg-indigo-100 text-indigo-800" do
          person.member_number
        end

        # Historique si disponible (préchargé par la liste : pas de requête par ligne)
        history_count = person.member_number_histories.size
        if history_count > 1
          history_badge = content_tag :span,
                                      class: "member-number-history px-1 inline-flex text-xs leading-4 font-medium rounded bg-gray-100 text-gray-600 ml-1",
                                      title: "Historique: #{history_count} numéro(s)" do
            "+#{history_count - 1}"
          end
          current_number + history_badge
        else
          current_number
        end
      else
        content_tag :span,
                    class: "member-number-missing px-2 inline-flex text-xs leading-5 font-semibold rounded-full bg-gray-100 text-gray-500" do
          "Non assigné"
        end
      end
    end
  end
end
