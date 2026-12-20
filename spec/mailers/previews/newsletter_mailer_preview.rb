# frozen_string_literal: true

class NewsletterMailerPreview < ActionMailer::Preview
  def confirm = NewsletterMailer.confirm(NewsletterSubscriber.new(id: 0, email: "lea@example.com"))
end
