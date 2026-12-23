# frozen_string_literal: true

module Admin
  module Members
    class MemberInfoComponent < ViewComponent::Base
      def initialize(user:, person:, is_person_without_user: false, current_user: nil, contact_visible: true, is_deleted: false)
        @user = user
        @person = person
        @is_person_without_user = is_person_without_user
        @current_user = current_user
        @contact_visible = contact_visible
        @is_deleted = is_deleted
      end

      private

      attr_reader :user, :person, :is_person_without_user, :current_user, :contact_visible, :is_deleted

      # A contact detail, or dots when it is shown on request only (ContactPrivacyHelper).
      def sensitive(value)
        return value if contact_visible

        content_tag(:span, "•••", class: "text-gray-400", title: t("admin.members.member_info.hidden_value"),
                                  aria: { label: t("admin.members.member_info.hidden_value") })
      end

      def display_value(value)
        value.presence || content_tag(:span, "Non renseigné", class: "text-gray-400 italic")
      end

      def display_date(date)
        return content_tag(:span, "Non renseigné", class: "text-gray-400 italic") if date.blank?

        if date.is_a?(String)
          Date.parse(date).strftime("%d/%m/%Y")
        else
          date.strftime("%d/%m/%Y")
        end
      rescue StandardError
        content_tag(:span, "Date invalide", class: "text-gray-400 italic")
      end

      def display_address
        return display_value(nil) if person.address.blank?

        address_parts = [ person.address, person.zip_code, person.town, person.country ].compact.compact_blank

        # Format sur 3 lignes : Adresse, Code Postal + Ville, Pays
        if address_parts.length >= 3
          address_line = address_parts[0]
          city_line = "#{address_parts[1]} #{address_parts[2]}"
          country_line = address_parts[3] if address_parts[3]

          content = content_tag(:div, address_line, class: "block")
          content += content_tag(:div, city_line, class: "block")
          content += content_tag(:div, country_line, class: "block") if country_line
          content.html_safe
        else
          address_parts.join(", ")
        end
      end

      # A tick or a cross, with the word for screen readers: a coloured dot alone said nothing.
      def preference_mark(enabled)
        safe_join([
          content_tag(:i, nil, class: "fas #{enabled ? 'fa-check text-brand-primary' : 'fa-xmark text-gray-400'} mr-2 w-4 shrink-0 text-center", aria: { hidden: true }),
          content_tag(:span, enabled ? t("yes", default: "Oui") : t("no", default: "Non"), class: "sr-only")
        ])
      end
    end
  end
end
