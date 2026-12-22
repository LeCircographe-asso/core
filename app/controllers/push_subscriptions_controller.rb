# frozen_string_literal: true

# Notifications on the device in use (docs/development/push_notifications.md). Singular resource: the
# signed cookie set here says which subscription is this device's, so no id travels in the address.
class PushSubscriptionsController < ApplicationController
  before_action :ensure_push_notifications_available!, except: :destroy # turning off stays possible
  rate_limit to: 10, within: 10.minutes, only: %i[create test], by: -> { Current.user.id },
             with: -> { redirect_to settings_path, alert: t("push_subscriptions.too_many"), status: :see_other }

  def create
    subscription = PushSubscription.register(user: Current.user, user_agent: request.user_agent.to_s.first(255), **subscription_params)

    if subscription.persisted? && subscription.errors.empty?
      cookies.signed.permanent[:push_subscription_id] = { value: subscription.id, **SESSION_COOKIE_OPTS }
      redirect_to settings_path, notice: t(".enabled"), status: :see_other
    else
      redirect_to settings_path, alert: t(".failed"), status: :see_other
    end
  end

  def destroy
    forget_push_subscription
    redirect_to settings_path, notice: t(".disabled"), status: :see_other
  end

  def test
    return redirect_to(settings_path, alert: t(".not_enabled"), status: :see_other) unless current_push_subscription

    PushNotificationJob.perform_later(current_push_subscription, title: AssociationProfile.name, body: t(".body"), path: settings_path)
    redirect_to settings_path, notice: t(".sent"), status: :see_other
  end

  private

  def subscription_params
    params.expect(push_subscription: %i[endpoint p256dh_key auth_key]).to_h.symbolize_keys
  end

  def ensure_push_notifications_available!
    redirect_to settings_path, alert: t("push_subscriptions.unavailable"), status: :see_other unless push_notifications_available?
  end
end
