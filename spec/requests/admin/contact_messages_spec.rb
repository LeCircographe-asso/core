# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin::ContactMessages", type: :request do
  let(:admin) { create(:user, :admin) }
  let!(:message) { ContactMessage.create!(name: "Jane", email: "jane@example.com", category: "technical", body: "Le site plante") }

  it "lists pending messages and shows one" do
    login_as(admin)

    get admin_contact_messages_path
    expect(response.body).to include("Jane", "Le site plante")

    get admin_contact_message_path(message)
    expect(response).to have_http_status(:success)
  end

  it "marks a message as handled and hides it from the pending list" do
    login_as(admin)

    patch handle_admin_contact_message_path(message)

    expect(message.reload).to have_attributes(status: "handled", handled_by_user: admin)
    get admin_contact_messages_path
    expect(response.body).not_to include("Le site plante")
  end

  it "is refused to volunteers" do
    login_as(create(:user, :volunteer))

    patch handle_admin_contact_message_path(message)

    expect(message.reload).to be_pending
  end
end
