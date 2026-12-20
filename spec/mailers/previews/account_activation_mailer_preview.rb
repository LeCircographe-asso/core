# frozen_string_literal: true

class AccountActivationMailerPreview < ActionMailer::Preview
  include SampleRecords

  def invite = AccountActivationMailer.invite(sample_person)
end
