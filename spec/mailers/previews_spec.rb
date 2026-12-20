# frozen_string_literal: true

require "rails_helper"
require_relative "previews/sample_records"
Rails.root.glob("spec/mailers/previews/*_preview.rb").each { |file| require file }

# Every email goes through its preview (the ones at /rails/mailers in development): a missing text
# version, an untranslated text, a lost logo or a class that no email client will style fails here.
RSpec.describe "Mailer previews", type: :mailer do # rubocop:disable RSpec/DescribeClass
  before { create(:user, system_role: :super_admin) }

  previews = ActionMailer::Preview.all

  it "has one for every email" do
    ApplicationMailer.descendants.each do |mailer|
      emails = "#{mailer.name}Preview".constantize.emails
      mailer.public_instance_methods(false).each do |action|
        expect(emails).to include(a_string_starting_with(action.to_s)), "#{mailer.name}##{action} has no preview"
      end
    end
  end

  previews.flat_map { |preview| preview.emails.map { |email| [ preview, email ] } }.each do |preview, email|
    it "renders #{preview.preview_name}##{email} with the shared design, in every language" do
      I18n.available_locales.each do |locale|
        mail = I18n.with_locale(locale) { preview.call(email) }
        html = mail.html_part.decoded.force_encoding("UTF-8")
        text = mail.text_part.decoded.force_encoding("UTF-8")

        [ html, text ].each { |body| expect(body).not_to match(/translation[ _]missing/i) }
        expect(html).to include("/email-logo.png", "/email-icon.png", AssociationProfile.address)
        expect(html.scan("<html").size).to eq(1)
        expect(html).not_to match(/<style|\sclass=/)
        expect(text).not_to match(/<\w+[ >]/)
      end
    end
  end

  it "points to images that exist, as PNG" do
    %w[email-logo.png email-icon.png].each do |name|
      expect(Rails.public_path.join(name).binread(8)).to eq("\x89PNG\r\n\x1A\n".b)
    end
  end
end
