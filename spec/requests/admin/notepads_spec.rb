# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin::Notepads", type: :request do
  let(:admin) { create(:user, :admin) }
  before { login_as(admin) }

  describe "GET /admin/notepad/edit" do
    it "retourne 200" do
      get edit_admin_notepad_path
      expect(response).to have_http_status(:ok)
    end

    it "affiche le contenu enregistré" do
      Notepad.current.update!(body: "Contenu de test")
      get edit_admin_notepad_path
      expect(response.body).to include("Contenu de test")
    end
  end

  describe "PATCH /admin/notepad" do
    it "enregistre en base et redirige vers le dashboard" do
      patch admin_notepad_path, params: { notepad: "Nouveau contenu" }
      expect(Notepad.current.body).to eq("Nouveau contenu")
      expect(Notepad.count).to eq(1)
      expect(response).to redirect_to(admin_dashboard_index_path)
    end

    # Le bloc-notes est écrit par l'accueil et lu par les admins : du HTML saisi doit rester du texte.
    it "shows HTML written by a volunteer as plain text on the dashboard" do
      login_as(create(:user, :volunteer))
      patch admin_notepad_path, params: { notepad: %(Clés au bureau <a href="https://example.test">ici</a>) }

      login_as(admin)
      get admin_dashboard_index_path

      expect(response.body).to include("Clés au bureau &lt;a href=&quot;https://example.test&quot;&gt;ici&lt;/a&gt;")
      expect(Nokogiri::HTML(response.body).at_css(%(a[href="https://example.test"]))).to be_nil
    end
  end
end
