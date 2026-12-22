# frozen_string_literal: true

class ExceptionalClosure < ApplicationRecord
  belongs_to :updated_by_user, class_name: "User", optional: true

  # Another closure, or other dates: the members may be told again.
  before_update -> { self.announced_at = nil }, if: -> { changed.intersect?(%w[active label ends_on]) }

  # Singleton : au plus une ligne pertinente à la fois, pas d'historique de périodes.
  def self.current
    first_or_create!
  end

  def in_effect?
    active? && (ends_on.blank? || ends_on >= Date.current)
  end

  # Notification to the Circus members (docs/development/push_notifications.md). Saving a closure never
  # sends it: the team reads the text and the number of people, then asks for it (#announce!).
  def announcement_title = I18n.t("push_notifications.exceptional_closure.title")

  def announcement_body
    closed = if ends_on
      I18n.t("push_notifications.exceptional_closure.until", date: I18n.l(ends_on, format: :long))
    else
      I18n.t("push_notifications.exceptional_closure.no_end")
    end
    [ label.presence, closed ].compact.join(" : ").upcase_first
  end

  # The people a closure concerns: their membership covers today and gives access to the training.
  def concerned_memberships = Membership.ongoing.opening_training

  # Devices of their accounts.
  def announcement_devices
    PushSubscription.where(user: User.not_deleted.where(person_id: concerned_memberships.select(:person_id)))
  end

  # Returns :sent, or why nothing was sent. `body` is the text the sender read: if the closure changed
  # meanwhile, nothing goes out. The lock stops a double click from sending twice.
  def announce!(body:, by:)
    recipients = nil
    refusal = with_lock do
      next :not_in_effect unless in_effect?
      next :already_sent if announced_at
      next :changed if body != announcement_body
      next :nobody if (recipients = announcement_devices.distinct.count(:user_id)).zero?

      update!(announced_at: Time.current)
      nil
    end
    return refusal if refusal

    announcement_devices.notify(title: announcement_title, body:, path: "/")
    ActiveSupport::Notifications.instrument("exceptional_closure.announced", actor_id: by.id, recipients:, message: body)
    :sent
  end
end
