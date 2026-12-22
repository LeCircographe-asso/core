# frozen_string_literal: true

module Admin
  module ExceptionalClosures
    # Notifies the Circus members of the closure in effect, once, after a confirmation
    # (admin/exceptional_closures/_announcement).
    class AnnouncementsController < BaseController
      require_permission "exceptional_closures.notify"

      def create
        result = PushSubscription.available? ? ExceptionalClosure.current.announce!(body: params[:body].to_s, by: current_user) : :unavailable
        redirect_to admin_opening_hours_path, (result == :sent ? :notice : :alert) => t(".#{result}"), status: :see_other
      end
    end
  end
end
