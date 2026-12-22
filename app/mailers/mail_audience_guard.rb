# frozen_string_literal: true

# Mail interceptor for production, rehearsed on staging (config.x.mail_audience_guard in their
# environment files): who may receive an email is opened step by step by a super admin, on the
# feature flags page.
#
#   1. Nothing switched on: the team only. Active volunteer, admin and super admin accounts, and
#      the association's own inboxes (contact form, backup alerts). Plus, for everyone, the access
#      emails a person asks for (ACCESS: activation link, password link).
#   2. `membership_reminder_emails`: also the reminders of a membership about to end.
#   3. `member_emails`: everyone. The guard lets every email through.
#
# A recipient who may not receive the email is removed (To, Cc, Bcc); an email left with no
# recipient is not sent. Each filtered email logs one line, with masked addresses.
class MailAudienceGuard
  FIELDS = %i[to cc bcc].freeze
  # Set by ApplicationMailer on every email: "user_mailer#membership_expiration_reminder".
  KIND_HEADER = "X-Circographe-Mail"
  MEMBERSHIP_REMINDERS = %w[user_mailer#membership_expiration_reminder].freeze
  # Decision of 2026-12-22: the links a person asks for to get into their own account leave at every
  # step, and so does the notice that follows a password change. Without them nobody outside the team
  # could sign in while the pages said that an email had been sent.
  ACCESS = %w[account_activation_mailer#invite passwords_mailer#reset passwords_mailer#account_closed passwords_mailer#changed].freeze
  TEAM_ROLES = %w[volunteer admin super_admin].freeze

  class << self
    # Only where the guard is installed; elsewhere (development, test) nothing is held back.
    def enforced? = Rails.application.config.x.mail_audience_guard == true

    # Members receive nothing yet: the admin says so, and the public newsletter form is hidden.
    def team_only? = enforced? && !FeatureFlag.enabled?(:member_emails)

    def membership_reminders_open?
      !enforced? || FeatureFlag.enabled?(:member_emails) || FeatureFlag.enabled?(:membership_reminder_emails)
    end

    # Returns :delivered, :filtered (some recipients removed) or :suppressed.
    def delivering_email(message)
      return :delivered if open_to_everyone?(message)

      team = team_addresses
      blocked = FIELDS.flat_map do |field|
        kept, removed = Array(message.public_send(field)).partition { |address| team.include?(address.to_s.downcase) }
        message.public_send("#{field}=", kept.presence)
        removed
      end
      return :delivered if blocked.empty?

      outcome = FIELDS.all? { |field| Array(message.public_send(field)).empty? } ? :suppressed : :filtered
      message.perform_deliveries = false if outcome == :suppressed
      log(outcome, message, blocked)
      outcome
    end

    def team_addresses
      accounts = User.not_deleted.where(system_role: TEAM_ROLES).joins(:person).pluck(:email_address, "people.email").flatten
      inboxes = [ AssociationProfile.email ] + ENV.select { |key, _| key.start_with?("CONTACT_EMAIL_") }.values
      (accounts + inboxes).compact_blank.map(&:downcase).to_set
    end

    private

    def open_to_everyone?(message)
      return true if FeatureFlag.enabled?(:member_emails)

      kind = message.header[KIND_HEADER]&.value
      ACCESS.include?(kind) || (FeatureFlag.enabled?(:membership_reminder_emails) && MEMBERSHIP_REMINDERS.include?(kind))
    end

    # j***@example.org: enough to follow a flow in the logs without storing full addresses.
    def mask(address)
      local, domain = address.to_s.split("@", 2)
      domain ? "#{local.to_s[0]}***@#{domain}" : "***"
    end

    def log(outcome, message, blocked)
      Rails.logger.info(
        "[MailAudienceGuard] #{outcome} kind=#{message.header[KIND_HEADER]&.value} " \
        "subject=#{message.subject.to_s.truncate(80).inspect} blocked=#{blocked.map { |address| mask(address) }.join(',')}"
      )
    end
  end
end
