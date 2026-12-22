# frozen_string_literal: true

module Admin
  module Members
    class MemberTabsComponent < ViewComponent::Base
      def initialize(active_tab: "personal")
        @active_tab = active_tab
      end

      private

      attr_reader :active_tab

      def tabs
        [
          { id: "personal", label: "Infos", icon: "fa-user" },
          { id: "membership", label: "Adhésion", icon: "fa-id-card" },
          { id: "payments", label: "Paiements", icon: "fa-receipt" }
        ]
      end

      # The selected look follows aria-selected, kept up to date by tabs_controller.js.
      TAB_CLASS = "tab-button w-full flex-1 border-b-2 border-transparent px-2 py-3 text-center text-sm font-medium text-gray-500 " \
                  "not-aria-selected:hover:border-gray-300 not-aria-selected:hover:text-gray-700 " \
                  "aria-selected:border-brand-accent aria-selected:font-semibold aria-selected:text-brand-accent"
    end
  end
end
