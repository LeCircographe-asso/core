# frozen_string_literal: true

require "rails_helper"

RSpec.describe People::UserAccountCreator do
  describe "#call" do
    it "sends welcome flow explicitly when creating a user" do
      person = create(:person, email: "creator.flow@example.com")
      service = described_class.new(
        person: person,
        email_address: "creator.flow@example.com",
        system_role: "admin",
        created_by_admin: true
      )

      expect_any_instance_of(User).to receive(:welcome_send).once.and_call_original

      result = service.call

      expect(result.success?).to be(true)
      expect(result.created).to be(true)
      expect(result.user).to be_present
    end

    it "skips the welcome email when asked to (seeds)" do
      person = create(:person, email: "seed.flow@example.com")

      expect_any_instance_of(User).not_to receive(:welcome_send)

      result = described_class.new(person: person, email_address: "seed.flow@example.com", send_welcome_email: false).call

      expect(result.success?).to be(true)
    end
  end
end
