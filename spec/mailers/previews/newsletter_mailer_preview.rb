# frozen_string_literal: true

class NewsletterMailerPreview < ActionMailer::Preview
  def confirm = NewsletterMailer.confirm("lea@example.com")
end
