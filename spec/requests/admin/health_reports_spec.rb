# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Admin::HealthReports', type: :request do
  let(:admin) { create(:user, :admin) }

  before { login_as(admin) }

  it 'renders the health report' do
    create(:user)
    create(:person)

    get admin_health_reports_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Rapport d&#39;intégrité")
    expect(response.body).to include('Utilisateurs sans Person')
    expect(response.body).to include('Paiements sans ligne')
    expect(response.body).to include('Totaux incohérents')
    expect(response.body).to include('Lignes don legacy')
    expect(response.body).to include('Cotisations incoherentes')
  end

  it 'lists the records to check with a link to fix each one' do
    child = create(:person, first_name: 'Nina', birth_date: 10.years.ago.to_date, emergency_contact_name: nil, emergency_contact_phone: nil)

    get admin_health_reports_path

    section = Nokogiri::HTML(response.body).at_css('#people_to_review')
    expect(section.text).to include('Nina', "Mineur sans contact d'urgence")
    expect(section.at_css("a[href='#{edit_admin_member_profile_path(child)}']")).to be_present
  end
end
