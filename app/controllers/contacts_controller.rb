# frozen_string_literal: true

# Formulaire de contact public (lot 2, C1–C4) : le message est enregistré, puis l'équipe est notifiée.
class ContactsController < ApplicationController
  allow_unauthenticated_access only: :create
  rate_limit to: 5, within: 1.hour, only: :create, with: -> { respond_with_error(t("contacts.create.rate_limited")) }

  # Champ invisible : seul un robot le remplit.
  HONEYPOT_FIELD = :website
  ROOM_BOOKING_FIELDS = %i[
    project_name starts_on ends_on daily_start_time daily_end_time participants_count technical_needs
  ].freeze

  def create
    return respond_with_success if params[HONEYPOT_FIELD].present?

    @contact_message = ContactMessage.new(contact_params)
    @room_booking = build_room_booking
    errors = submission_errors
    return respond_with_error(errors.to_sentence) if errors.any?

    save_submission
    notify_team
    @room_booking&.notify_requester! # accusé de réception
    respond_with_success
  end

  private

  def contact_params
    params.permit(:name, :email, :category, :message).to_h.symbolize_keys
          .then { |attrs| { name: attrs[:name], email: attrs[:email], category: attrs[:category], body: attrs[:message] } }
  end

  # Détails d'une demande de salle. Sans eux (ancienne page, sans JavaScript), le message seul suffit.
  def build_room_booking
    return unless FeatureFlag.enabled?(:room_booking)
    return unless @contact_message.category == "creative_hosting"

    attributes = params.permit(room_booking: ROOM_BOOKING_FIELDS)[:room_booking]
    RoomBooking.new_from(@contact_message, **attributes.to_h.symbolize_keys) if attributes
  end

  # Le message et sa demande de salle sont enregistrés ensemble, ou pas du tout.
  def save_submission
    ContactMessage.transaction do
      @contact_message.save!
      @room_booking&.save!(context: :public_request)
    end
  end

  # Nom, email et texte viennent du message : leurs erreurs ne sont montrées qu'une fois.
  def submission_errors
    @contact_message.validate
    @room_booking&.validate(:public_request)
    booking_errors = @room_booking ? @room_booking.errors.select { |error| ROOM_BOOKING_FIELDS.include?(error.attribute) } : []
    @contact_message.errors.full_messages + booking_errors.map(&:full_message)
  end

  # Sans adresse configurée ou si la mise en file échoue (Active Job renvoie false sur EnqueueError,
  # sans lever), le message reste dans la boîte admin : on le signale sans échouer ni dupliquer.
  def notify_team
    notify_team_devices
    return log_kept_in_inbox("no CONTACT_EMAIL_* configured") unless @contact_message.recipient_email
    return if ContactMailer.new_message(@contact_message).deliver_later

    log_kept_in_inbox("notification could not be enqueued")
  end

  # A room request is followed in « Réservations », any other message in « Messages reçus ». The
  # subject or the dates only: the name and the text are not for a locked screen.
  def notify_team_devices
    return notify_room_booking_devices if @room_booking

    PushSubscription.where(user: User.allowed_to("contact_messages.manage")).notify(
      title: t("push_notifications.contact_message.title"),
      body: t("contact_messages.categories.#{@contact_message.category}"),
      path: admin_contact_message_path(@contact_message)
    )
  end

  def notify_room_booking_devices
    PushSubscription.where(user: User.allowed_to("room_bookings.manage")).notify(
      title: t("push_notifications.room_booking.title"),
      body: helpers.room_booking_dates(@room_booking).upcase_first,
      path: admin_room_booking_path(@room_booking)
    )
  end

  def log_kept_in_inbox(reason)
    Rails.logger.error("[ContactsController] #{reason}: contact message ##{@contact_message.id} kept in the admin inbox only")
  end

  # Reprend la saisie même quand la limite d'envois refuse la requête avant l'action : le texte n'est pas perdu.
  def form_values
    @contact_message ||= ContactMessage.new(contact_params)
    @room_booking ||= build_room_booking

    { name: @contact_message.name, email: @contact_message.email, category: @contact_message.category, message: @contact_message.body,
      room_booking: @room_booking }
  end

  def respond_with_success
    respond_to do |format|
      format.turbo_stream do
        # Le flash est vidé : l'erreur d'un envoi précédent ne reste pas à côté du « Merci ».
        render turbo_stream: [
          turbo_stream.update("contact_form", partial: "pages/contact/form_inner", locals: { contact: {}, status: :success }),
          turbo_stream.update(ProfileSectionDomIds::FLASH_FRAME, "")
        ]
      end
      format.html { redirect_to page_path("contact_us"), notice: t("contacts.create.sent_notice") }
    end
  end

  def respond_with_error(message)
    respond_to do |format|
      format.turbo_stream do
        flash.now[:alert] = message
        # Le flash vit hors du frame du formulaire : les deux sont mis à jour dans la même réponse.
        # update garde le frame en place : avec replace, une deuxième erreur ne s'affichait plus.
        render turbo_stream: [
          turbo_stream.update("contact_form", partial: "pages/contact/form_inner", locals: { contact: form_values, status: :error }),
          turbo_stream.update(ProfileSectionDomIds::FLASH_FRAME, partial: "shared/flash")
        ]
      end
      format.html { redirect_to page_path("contact_us"), alert: message }
    end
  end
end
