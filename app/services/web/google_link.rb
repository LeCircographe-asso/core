# frozen_string_literal: true

module Web
  # Links a Google identity to the signed-in account (docs/domain/happy_path_flows.md §10): from the
  # settings, or from the offer shown after a password sign-in. The account keeps its login email;
  # the Google email may be another one, since the person is already signed in.
  class GoogleLink
    Result = Struct.new(:success?, :refusal, keyword_init: true)

    def initialize(user:, identity:)
      @user = user
      @identity = identity
    end

    def call
      return refused(:unverified_email) unless identity&.complete?
      return Result.new(success?: true) if user.uid == identity.uid
      return refused(:already_linked) if user.uid.present?
      return refused(:taken) if User.where.not(id: user.id).exists?(provider: GoogleSignIn::PROVIDER, uid: identity.uid)

      user.update!(provider: GoogleSignIn::PROVIDER, uid: identity.uid)
      UserMailer.google_linked(user, identity.email).deliver_later
      ActiveSupport::Notifications.instrument("account.google_linked", user_id: user.id)
      Result.new(success?: true)
    rescue ActiveRecord::RecordNotUnique
      refused(:taken)
    end

    private

    attr_reader :user, :identity

    def refused(reason)
      Result.new(success?: false, refusal: reason)
    end
  end
end
