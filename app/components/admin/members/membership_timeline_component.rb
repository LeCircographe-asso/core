# frozen_string_literal: true

module Admin
  module Members
    # Parcours d'adhésion d'un membre (admin uniquement) : voir People::MembershipTimeline.
    class MembershipTimelineComponent < ViewComponent::Base
      def initialize(person:)
        @events = People::MembershipTimeline.new(person).events
      end

      def render?
        @events.any?
      end

      private

      attr_reader :events

      def label(event)
        details = event.details.transform_values { |value| value.is_a?(Date) ? l(value) : value }
        t("admin.members.membership_timeline.kinds.#{event.kind}", **details)
      end
    end
  end
end
