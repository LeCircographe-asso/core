# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin::WhatsappLinks", type: :request do
  let(:new_url) { "https://chat.whatsapp.com/AbCdEf123456" }

  it "lets an admin change the link: the site shows it with a QR code drawn from it, and the journal keeps it" do
    login_as(create(:user, :admin))

    get edit_admin_whatsapp_link_path
    expect(response.body).to include(AssociationProfile.social(:whatsapp))

    expect { patch admin_whatsapp_link_path, params: { whatsapp_url: " #{new_url} " } }
      .to change { JournalEntry.where(event: "site_setting.updated").count }.by(1)
    expect(AssociationProfile.social(:whatsapp)).to eq(new_url)

    get contact_path
    expect(response.body).to include(new_url).and include("<svg")
    expect(response.body).not_to include("whatsApp-QRcode")
  end

  it "refuses a link that is not a WhatsApp invitation and keeps the former one" do
    login_as(create(:user, :admin))
    former = AssociationProfile.social(:whatsapp)

    patch admin_whatsapp_link_path, params: { whatsapp_url: "https://example.com/groupe" }

    expect(response).to have_http_status(:unprocessable_content)
    expect(AssociationProfile.social(:whatsapp)).to eq(former)
  end

  it "keeps volunteers out" do
    login_as(create(:user, :volunteer))

    patch admin_whatsapp_link_path, params: { whatsapp_url: new_url }

    expect(response).to redirect_to(admin_dashboard_index_path)
    expect(SiteSetting.count).to eq(0)
  end
end
