# frozen_string_literal: true

require "rails_helper"

RSpec.describe AssociationProfile, type: :request do
  let(:other_association) do
    {
      name: "La Fabrique", short_name: "Fabrique", description: "Lieu partagé.", email: "bonjour@fabrique.example",
      noreply_email: "no-reply@fabrique.example", website: "fabrique.example", siret: " 123 456 789 00012 ",
      address: { street: "1 rue Neuve", postal_code: "69001", city: "Lyon", country: "France" },
      registered_office: { street: "2 place Haute", postal_code: "69100", city: "Villeurbanne", country: "France" },
      map: { lat: 45.76, lng: 4.83 },
      social: { facebook: "https://facebook.example/fabrique", instagram: "", whatsapp: nil }
    }
  end

  it "reads the identity of this installation from config/association.yml" do
    expect(described_class.name).to eq(Rails.application.config_for(:association)[:name])
    expect(described_class.address).to be_present
  end

  context "with another association's settings" do
    before { allow(described_class).to receive(:settings).and_return(other_association) }

    it "joins the address, with the country only when asked" do
      expect(described_class.address).to eq("1 rue Neuve, 69001 Lyon")
      expect(described_class.address(country: true)).to eq("1 rue Neuve, 69001 Lyon, France")
    end

    it "uses the registered office for legal matters, and the address when it is not filled in" do
      expect(described_class.registered_office).to eq("2 place Haute, 69100 Villeurbanne")

      allow(described_class).to receive(:settings).and_return(other_association.merge(registered_office: { street: "", city: nil }))
      expect(described_class.registered_office).to eq("1 rue Neuve, 69001 Lyon")
    end

    it "treats empty values as missing" do
      expect(described_class.siret).to eq("123 456 789 00012")
      expect(described_class.social(:facebook)).to eq("https://facebook.example/fabrique")
      expect(described_class.social(:instagram)).to be_nil
      expect(described_class.social(:whatsapp)).to be_nil
    end

    it "shows up in the legal pages and the emails" do
      get page_path("terms")
      expect(response.body).to include("La Fabrique", "2 place Haute, 69100 Villeurbanne", "1 rue Neuve, 69001 Lyon", "123 456 789 00012")
      expect(response.body).not_to include("[Numéro de l&#39;association]")

      get page_path("privacy_policy")
      expect(response.body).to include("bonjour@fabrique.example", "2 place Haute, 69100 Villeurbanne")
    end
  end

  it "shows a placeholder while the SIRET number is not filled in" do
    allow(described_class).to receive(:settings).and_return(other_association.merge(siret: ""))

    get page_path("terms")

    expect(response.body).to include("[Numéro de l&#39;association]")
  end
end
