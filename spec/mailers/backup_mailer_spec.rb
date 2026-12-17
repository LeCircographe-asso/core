# frozen_string_literal: true

require "rails_helper"

RSpec.describe BackupMailer, type: :mailer do
  describe "#snapshot_failed" do
    let(:errors) { [ "gdrive-crypt:production: rclone failed: quota exceeded", "Umami dump missing" ] }

    it "alerts every active super admin, and only them" do
      boss = create(:user, system_role: :super_admin)
      create(:user, system_role: :admin)
      create(:user, system_role: :super_admin, deleted: true, deleted_at: 1.day.ago)

      mail = described_class.snapshot_failed(errors)

      expect(mail.to).to eq([ boss.email_address ])
      expect(mail.subject).to eq("[#{AssociationProfile.name}] #{I18n.t('mailers.backup_mailer.snapshot_failed.subject', environment: 'test')}")
    end

    it "lists every error and links to the bug reports, in both parts" do
      create(:user, system_role: :super_admin)

      mail = described_class.snapshot_failed(errors)

      [ mail.html_part, mail.text_part ].each do |part|
        expect(part.body.decoded.force_encoding("UTF-8")).to include("quota exceeded", "Umami dump missing", "/admin/bug_reports")
      end
    end

    it "sends nothing when there is no super admin" do
      expect(described_class.snapshot_failed(errors).message).to be_a(ActionMailer::Base::NullMail)
    end
  end
end
