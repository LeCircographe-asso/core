# frozen_string_literal: true

# Emails au demandeur d'une réservation de la salle, un par statut (RoomBooking::REQUESTER_EMAIL_STATUSES).
# Même gabarit : le texte change, le récapitulatif reste. « Répondre » écrit à l'équipe.
# params[:note] : mot facultatif de l'équipe, ajouté sous la première phrase.
class RoomBookingMailer < ApplicationMailer
  # Étiquette à part : les réponses des compagnies ne se mélangent pas à celles des membres. Elle sert
  # aux filtres Gmail (docs/mailers/mailjet.md), à ne pas changer sans mettre à jour la boîte.
  self.subject_prefix = "[#{AssociationProfile.name} · Salle]"
  self.invites_reply = false # its emails carry their own sentence, in the formal "vous"

  helper RoomBookingsHelper

  RoomBooking::REQUESTER_EMAIL_STATUSES.each do |status|
    define_method(status) { status_email(status) }
  end

  private

  def status_email(status)
    @room_booking = params[:room_booking]
    @status = status
    @note = params[:note]
    mail(to: @room_booking.contact_email, reply_to: @room_booking.team_email,
         subject: I18n.t("mailers.room_booking_mailer.#{status}.subject", project: @room_booking.project_name),
         template_name: "status")
  end
end
