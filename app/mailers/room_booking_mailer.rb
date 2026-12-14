# frozen_string_literal: true

# Emails au demandeur d'une réservation de la salle, un par statut (RoomBooking::REQUESTER_EMAIL_STATUSES).
# Même gabarit : le texte change, le récapitulatif reste. « Répondre » écrit à l'équipe.
class RoomBookingMailer < ApplicationMailer
  helper RoomBookingsHelper

  RoomBooking::REQUESTER_EMAIL_STATUSES.each do |status|
    define_method(status) { status_email(status) }
  end

  private

  def status_email(status)
    @room_booking = params[:room_booking]
    @status = status
    mail(to: @room_booking.contact_email, reply_to: @room_booking.team_email,
         subject: I18n.t("mailers.room_booking_mailer.#{status}.subject", project: @room_booking.project_name),
         template_name: "status")
  end
end
