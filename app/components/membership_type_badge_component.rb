# frozen_string_literal: true

# The running membership of a person, by its category (Basique, Cirque…), never by the type's free name.
class MembershipTypeBadgeComponent < ViewComponent::Base
  BASE_CLASS = "px-2 inline-flex text-xs leading-5 font-semibold rounded-full"

  def initialize(person:)
    @person = person
  end

  def badge_class
    return "#{BASE_CLASS} bg-gray-100 text-gray-800" unless category

    colours = category.opens_training? ? "bg-purple-100 text-purple-800" : "bg-blue-100 text-blue-800"
    "membership-badge #{BASE_CLASS} #{colours}"
  end

  def badge_text
    category ? t("membership_categories.membership_name", category: category.name) : t("admin.members.membership_type_badge.none")
  end

  private

  attr_reader :person

  def category
    return @category if defined?(@category)

    @category = person.current_membership&.membership_type&.membership_category
  end
end
