# frozen_string_literal: true

class MembershipStatusBadgeComponent < ViewComponent::Base
  def initialize(person:)
    @person = person
  end

  BADGE_BASE = "status-badge px-2 inline-flex text-xs leading-5 font-semibold rounded-full"
  BADGE_COLORS = {
    ongoing: "bg-green-100 text-green-800 cursor-help",
    expiring_soon: "bg-amber-100 text-amber-800 cursor-help",
    expired: "bg-red-100 text-red-800 cursor-help",
    none: "bg-gray-100 text-gray-800"
  }.freeze

  def badge_class
    "#{BADGE_BASE} #{BADGE_COLORS.fetch(status)}"
  end

  def status_text
    t("membership_status.#{status}")
  end

  def tooltip_text
    case status
    when :ongoing, :expiring_soon
      membership = person.current_membership
      t("membership_status.tooltip.ends_on", name: simplified_membership_name(membership.membership_type.name),
                                            date: l(membership.ended_at))
    when :expired
      membership = person.memberships.max_by(&:ended_at) # preloaded on list pages
      t("membership_status.tooltip.ended_on", name: simplified_membership_name(membership.membership_type.name),
                                             date: l(membership.ended_at))
    end
  end

  def tooltip_data
    return {} if status == :none

    { controller: "tooltip", 'tooltip-content-value': tooltip_text }
  end

  private

  attr_reader :person

  def status
    @status ||= person.membership_status
  end

  # Simplified membership name for tooltip - just the base type
  def simplified_membership_name(raw_name)
    name = raw_name.to_s.strip
    return "Adhésion" if name.blank?

    # Extract base type by removing common suffixes
    simplified = name.gsub(/\s+(complète|complete|standard|basique|basic)$/i, "")

    # Add "Adhésion" prefix if not already present
    if simplified.downcase.start_with?("adhesion") || simplified.downcase.start_with?("adhésion")
      simplified
    else
      "Adhésion #{simplified}"
    end
  end

  # Normalize membership display to avoid duplicated prefix like "Adhésion Adhésion ..."
  def normalized_membership_name(raw_name)
    name = raw_name.to_s.strip
    return "Adhésion" if name.blank?

    downcased = name.downcase
    if downcased.start_with?("adhesion ") || downcased.start_with?("adhésion ")
      # Name already contains the word, keep it as-is capitalized
      name.gsub(/^adhesion\s+/i, "Adhésion ").gsub(/^adhésion\s+/i, "Adhésion ")
    else
      "Adhésion #{name}"
    end
  end
end
