# frozen_string_literal: true

class UserMailerPreview < ActionMailer::Preview
  include SampleRecords

  def welcome_email = UserMailer.welcome_email(sample_user)

  def welcome_by_admin = UserMailer.welcome_by_admin(sample_user, "https://example.com/reset")

  def membership_expiration_reminder = UserMailer.membership_expiration_reminder(sample_membership)

  def email_change_verification = UserMailer.email_change_verification(sample_user, "nouvelle@example.com", "123456")

  def login_email_changed_by_staff = UserMailer.login_email_changed(sample_user, "ancienne@example.com")

  def login_email_changed_by_member
    UserMailer.login_email_changed(sample_user, "ancienne@example.com", by_staff: false)
  end

  def google_linked = UserMailer.google_linked(sample_user, "lea@example.com")
end
