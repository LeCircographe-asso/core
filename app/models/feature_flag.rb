# frozen_string_literal: true

# The app's feature flags.
#
# Switches are flipped by a super admin on /admin/feature_flags, with immediate effect. Until a
# switch is flipped, the server default applies (ENV variable read at boot). The other flags are
# only reported there: a wrong click on them would send real emails or record visits.
#
#   FeatureFlag.enabled?(:room_booking)
class FeatureFlag
  Entry = Data.define(:key, :enabled, :source, :setting) do
    def switchable? = source == :switch
  end

  # key => ENV variable of the server default (nil: fixed default, see .default).
  SWITCHES = {
    public_registration: "PUBLIC_REGISTRATION_ENABLED",
    room_booking: "ROOM_BOOKING_ENABLED",
    blog: nil,
    bug_report_widget: nil,
    google_sign_in: nil,
    # Who receives emails in production, beyond the team (MailAudienceGuard).
    membership_reminder_emails: nil,
    member_emails: nil
  }.freeze

  class << self
    def all
      SWITCHES.map { |key, setting| Entry.new(key, enabled?(key), :switch, setting) } + [
        Entry.new(:mailer_deliveries, ActionMailer::Base.perform_deliveries, :env, "MAILER_DELIVERIES_ENABLED")
      ]
    end

    def enabled?(key)
      states.fetch(key.to_s) { default(key) }
    end

    def default(key)
      case key.to_sym
      when :public_registration then Rails.application.config.x.public_registration_enabled
      when :room_booking then Rails.application.config.x.room_booking_enabled
      when :blog then true
      when :bug_report_widget then false
      when :google_sign_in then false # off until the Google keys are set and the journeys reviewed
      when :membership_reminder_emails, :member_emails then false # the team only, until a super admin opens them
      else raise ArgumentError, "Unknown switch: #{key}"
      end
    end

    # Returns false when the switch is already in that state (double click, stale page).
    def switch!(key, enabled:, by:)
      return false if enabled?(key) == enabled

      FeatureFlagChange.create!(flag: key.to_s, enabled:, changed_by_user: by)
      Current.feature_flag_states = nil
      ActiveSupport::Notifications.instrument("feature_flag.switched", flag: key.to_s, enabled:, actor_id: by&.id)
      true
    end

    private

    # One query per request, however many flags the page checks.
    def states
      Current.feature_flag_states ||= FeatureFlagChange.latest_states
    end
  end
end
