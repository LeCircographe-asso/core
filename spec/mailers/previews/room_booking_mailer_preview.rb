# frozen_string_literal: true

class RoomBookingMailerPreview < ActionMailer::Preview
  include SampleRecords

  RoomBooking::REQUESTER_EMAIL_STATUSES.each do |status|
    define_method(status) { RoomBookingMailer.with(room_booking: sample_room_booking).public_send(status) }
  end

  def confirmed_with_note
    RoomBookingMailer.with(room_booking: sample_room_booking, note: "Le badge est à l'accueil.\nÀ bientôt !").confirmed
  end
end
