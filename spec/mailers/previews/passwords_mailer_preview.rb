# frozen_string_literal: true

class PasswordsMailerPreview < ActionMailer::Preview
  include SampleRecords

  def reset = PasswordsMailer.reset(sample_user)

  def changed = PasswordsMailer.changed(sample_user)

  def account_closed = PasswordsMailer.account_closed(sample_user)
end
