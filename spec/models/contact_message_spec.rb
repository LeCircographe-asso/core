# frozen_string_literal: true

require "rails_helper"

RSpec.describe ContactMessage, type: :model do
  def build_message(**attrs)
    described_class.new({ name: "Jane", email: "jane@example.com", category: "general", body: "Bonjour" }.merge(attrs))
  end

  it "requires a known category and a body of at most 5000 characters" do
    expect(build_message(category: "other")).not_to be_valid
    expect(build_message(body: "a" * 5001)).not_to be_valid
    expect(build_message).to be_valid
  end

  describe ".to_handle" do
    let!(:message) { build_message.tap(&:save!) }
    let!(:room_request) { build_message(category: "creative_hosting").tap(&:save!) }

    before { create(:room_booking, contact_message: room_request) }

    it "leaves room requests to the room bookings", :room_booking_enabled do
      expect(described_class.to_handle).to contain_exactly(message)
    end

    it "keeps them while room booking is switched off, so that none is hidden" do
      expect(described_class.to_handle).to contain_exactly(message, room_request)
    end
  end

  it "records who handled the message and when" do
    message = build_message.tap(&:save!)
    staff = create(:user, :admin)

    message.mark_handled!(by: staff)

    expect(message.reload).to have_attributes(status: "handled", handled_by_user: staff, handled_at: be_present)
  end
end
