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

  describe "replying" do
    before { login_as(admin) }

    let(:subject_line) { "Re: [Contact · Technique / accès] Jane" }
    let(:reply_link) { Capybara.string(response.body).find_link(I18n.t("admin.contact_messages.show.reply"))[:href] }

    it "opens the association's Gmail, with the tagged subject" do
      allow(AssociationProfile).to receive(:gmail_account).and_return("asso@example.org")

      get admin_contact_message_path(message)

      uri = URI(reply_link)
      expect(uri.host).to eq("mail.google.com")
      expect(Rack::Utils.parse_query(uri.query)).to include("authuser" => "asso@example.org", "to" => "jane@example.com", "su" => subject_line)
    end

    it "opens the default mail app without a shared account" do
      allow(AssociationProfile).to receive(:gmail_account).and_return(nil)

      get admin_contact_message_path(message)

      expect(reply_link).to eq("mailto:jane@example.com?subject=#{ERB::Util.url_encode(subject_line)}")
    end
  end

  it "sends a room request to its booking instead of handling it here", :room_booking_enabled do
    request = ContactMessage.create!(name: "Cie", email: "cie@example.com", category: "creative_hosting", body: "Un projet de salle")
    booking = create(:room_booking, contact_message: request)
    login_as(admin)

    get admin_contact_messages_path
    expect(response.body).not_to include("Un projet de salle")
    get admin_contact_messages_path(status: "all")
    expect(response.body).to include("Un projet de salle", I18n.t("admin.contact_messages.index.in_room_bookings"))

    get admin_contact_message_path(request)
    expect(response.body).to include(admin_room_booking_path(booking))
    expect(response.body).not_to include(handle_admin_contact_message_path(request))
  end

  it "is refused to volunteers" do
    login_as(create(:user, :volunteer))

    patch handle_admin_contact_message_path(message)

    expect(message.reload).to be_pending
  end
end
