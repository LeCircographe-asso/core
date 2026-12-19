# frozen_string_literal: true

class ContactMailerPreview < ActionMailer::Preview
  include SampleRecords

  def new_message = ContactMailer.new_message(sample_contact_message)

  def new_message_with_room_request
    ContactMailer.new_message(sample_contact_message(category: "creative_hosting", room_booking: sample_room_booking))
  end
end
