# frozen_string_literal: true

require "rails_helper"

RSpec.describe BroadcastsSidebarBadge, type: :model do
  let(:stream) { described_class::STREAM }

  def new_message
    ContactMessage.create!(name: "Ada", email: "ada@example.com", category: "general", body: "Bonjour")
  end

  it "sends the new count of waiting messages when one arrives" do
    new_message

    expect { new_message }.to have_broadcasted_to(stream)
      .with(a_string_including('target="sidebar-badge-contact_messages"', ">2</span>"))
  end

  it "empties the counter once the last message is handled" do
    message = new_message.reload

    expect { message.handled! }.to have_broadcasted_to(stream)
      .with(a_string_including('id="sidebar-badge-contact_messages"').and(excluding(">1</span>")))
  end

  it "stays quiet when a message changes without changing status" do
    message = new_message.reload

    expect { message.update!(body: "Bonjour à tous") }.not_to have_broadcasted_to(stream)
  end

  it "sends the count of room requests received" do
    expect { create(:room_booking) }.to have_broadcasted_to(stream)
      .with(a_string_including('target="sidebar-badge-room_bookings"', ">1</span>"))
  end

  def excluding(text) = satisfy { |html| !html.include?(text) }
end
