# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Admin::Duplicates', type: :request do
  let(:admin) { create(:user, :admin) }

  before { login_as(admin) }

  describe 'GET /admin/duplicates' do
    it 'lists people sharing the same email' do
      # Person#email est unique + normalisé (EmailNormalizable), donc un doublon ne
      # peut pas naître d'une création normale — exactement le scénario qu'un import
      # en masse (Excel/Sheets, hors validations) pourrait produire. On simule ça
      # avec update_column pour forcer l'état, comme le ferait un import bugué.
      person_a = create(:person, email: 'shared@example.com')
      person_b = create(:person, email: 'other@example.com')
      # DB index is case-sensitive; insert_all bypasses normalize_email so a
      # case-variant collides logically (LOWER()) without violating the unique index.
      # rubocop:disable Rails/SkipsModelValidations -- deliberately bypassing normalize_email to simulate a bugged import
      Person.where(id: person_b.id).update_all(email: 'SHARED@example.com')
      # rubocop:enable Rails/SkipsModelValidations

      get admin_duplicates_path

      expect(response).to have_http_status(:success)
      expect(response.body).to include(person_a.full_name)
      expect(response.body).to include(person_b.full_name)
      expect(response.body).to include('Fiche à garder', 'À verser dedans')
    end

    it 'lists namesakes with their birth dates, whatever the accents or the case' do
      create(:person, first_name: 'Zoé', last_name: 'Martin', birth_date: Date.new(1990, 1, 2))
      create(:person, first_name: 'ZOE', last_name: 'MARTIN', birth_date: Date.new(1991, 3, 4))
      create(:person, first_name: 'Paul', last_name: 'Unique')

      get admin_duplicates_path

      expect(response.body).to include('Zoe Martin', '02/01/1990', '04/03/1991')
      expect(response.body).not_to include('Paul Unique')
    end

    it 'blocks volunteers' do
      login_as(create(:user, :volunteer))

      get admin_duplicates_path

      expect(response).to redirect_to(admin_dashboard_index_path)
    end
  end

  it 'cuts the list by group, never inside one, and says so' do
    stub_const('Admin::HealthReport::MAX_LIST', 1)
    create_list(:person, 3, first_name: 'Alice', last_name: 'Dupont')
    create_list(:person, 2, first_name: 'Bob', last_name: 'Martin')

    get admin_duplicates_path

    body = CGI.unescapeHTML(response.body)
    expect(body).to include(I18n.t('admin.duplicates.index.first_groups', shown: 1, total: 2))
    expect(body.scan(/name="target_person_id"/).size).to eq(3)
  end

  describe 'POST /admin/duplicates/merge' do
    it 'merges the selected records into the target and keeps only the target' do
      keep = create(:person, first_name: 'Keep', email: 'keep@example.com')
      merge_me = create(:person, first_name: 'MergeMe', email: 'mergeme@example.com')
      create(:membership, :circus_full, person: merge_me)

      post merge_admin_duplicates_path, params: {
        target_person_id: keep.id,
        source_person_ids: [ merge_me.id ]
      }

      expect(response).to redirect_to(admin_duplicates_path)
      expect(Person.exists?(merge_me.id)).to be false
      expect(keep.reload.memberships.count).to eq(1)
    end

    it 'merges nothing when one record of the group cannot be merged' do
      keep = create(:user).person
      first = create(:person, first_name: 'First')
      blocked = create(:user).person # two accounts cannot be merged

      post merge_admin_duplicates_path, params: { target_person_id: keep.id, source_person_ids: [ first.id, blocked.id ] }

      expect(flash[:alert]).to be_present
      expect(Person.where(id: [ first.id, blocked.id ]).count).to eq(2)
    end

    it 'redirects with an alert when nothing is selected' do
      post merge_admin_duplicates_path, params: {}

      expect(response).to redirect_to(admin_duplicates_path)
      follow_redirect!
      expect(response.body).to include(I18n.t('admin.duplicates.merge.missing_selection_alert'))
    end
  end
end
