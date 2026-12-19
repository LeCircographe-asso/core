# frozen_string_literal: true

class DonationMailerPreview < ActionMailer::Preview
  include SampleRecords

  def receipt_email = DonationMailer.receipt_email(sample_donation_receipt)
end
