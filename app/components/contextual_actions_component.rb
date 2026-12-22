# frozen_string_literal: true

class ContextualActionsComponent < ViewComponent::Base
  def initialize(person:)
    @person = person
  end

  def actions
    @actions ||= build_actions
  end

  private

  attr_reader :person

  def build_actions
    actions = []

    if person.can_activate_account?
      actions << { icon: :create_user_icon,
                   url: helpers.invite_account_admin_member_path(person),
                   class: "action-icon inline-flex items-center justify-center pointer-coarse:min-w-11 text-green-600 hover:text-green-800",
                   title: t("admin.members.member_actions.invite_account"),
                   data: { turbo_method: :post,
                           turbo_confirm: t("admin.members.member_actions.invite_account_confirm", name: person.full_name,
                                           email: helpers.contact_details_visible? ? person.email : helpers.masked_email(person.email)) } }
    end

    actions.concat(membership_actions_data)

    actions.compact
  end

  def membership_actions_data
    actions = []

    unless person.has_active_membership?
      actions << { icon: :add_icon,
                   url: helpers.admin_front_desk_path(person_id: person.id),
                   class: "action-icon inline-flex items-center justify-center pointer-coarse:min-w-11 text-green-600 hover:text-green-800",
                   title: "Ajouter une adhésion" }
    end

    actions
  end

  # Icônes SVG
  def create_user_icon
    content_tag(:svg,
                content_tag(:path, "",
                            "stroke-linecap": "round",
                            "stroke-linejoin": "round",
                            "stroke-width": "2",
                            d: "M18 9v3m0 0v3m0-3h3m-3 0h-3m-2-5a4 4 0 11-8 0 4 4 0 018 0zM3 20a6 6 0 0112 0v1H3v-1z"),
                class: "h-5 w-5",
                fill: "none",
                stroke: "currentColor",
                viewBox: "0 0 24 24")
  end

  def add_icon
    content_tag(:svg,
                content_tag(:path, "",
                            "stroke-linecap": "round",
                            "stroke-linejoin": "round",
                            "stroke-width": "2",
                            d: "M12 6v6m0 0v6m0-6h6m-6 0H6"),
                class: "h-5 w-5",
                fill: "none",
                stroke: "currentColor",
                viewBox: "0 0 24 24")
  end
end
