# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Admin::Dashboard', type: :request do
  describe 'GET /admin/dashboard' do
    context 'when not authenticated' do
      it 'redirects to login' do
        get admin_dashboard_index_path
        expect(response).to redirect_to(new_session_path)
      end
    end

    context 'when authenticated as no_role' do
      let(:user) { create(:user, system_role: :no_role) }

      before { login_as(user) }

      it 'redirects to root with alert' do
        get admin_dashboard_index_path
        expect(response).to redirect_to(root_path)
      end
    end

    context 'when authenticated as volunteer' do
      let(:volunteer) { create(:user, :volunteer) }

      before { login_as(volunteer) }

      it 'returns http success' do
        get admin_dashboard_index_path
        expect(response).to have_http_status(:success)
      end
    end

    context 'when authenticated as admin' do
      let(:admin) { create(:user, :admin) }

      before { login_as(admin) }

      it 'returns http success' do
        get admin_dashboard_index_path
        expect(response).to have_http_status(:success)
      end

      it 'counts people without the archived records, and opens the matching list', :aggregate_failures do
        create(:person).update!(deleted_at: Time.current)

        expect(Admin::DashboardStatsBuilder.call[:persons]).to eq(Person.active.count)
        expect(Person.count).to eq(Person.active.count + 1)

        get admin_dashboard_index_path
        expect(response.body).to include(admin_members_path(filter: 'with_expiring_membership'), admin_members_path(filter: 'with_active_membership'))
      end

      it 'shows the notepad' do
        Notepad.current.update!(body: 'Test notepad content')

        get admin_dashboard_index_path
        expect(response).to have_http_status(:success)
        expect(response.body).to include('Test notepad content')
      end

      it 'links each recent activity to what it is about' do
        membership = create(:membership)
        event = create(:event, creator: admin, created_at: 4.days.ago)

        get admin_dashboard_index_path

        panel = response.parsed_body.at_css('section[aria-labelledby="recent-activity-heading"]')
        expect(panel.at_css(%(a[href="#{admin_member_path(membership.person)}"])).text)
          .to include("#{membership.membership_type.name} : #{membership.person.full_name}")
        expect(panel.at_css(%(a[href="#{event_path(event)}"])).text).to include(event.name, 'il y a 4 jours')
      end

      it 'loads opening_hours from the database' do
        create(:opening_hour, day: :mardi, open_at: '09:00', close_at: '17:00', updated_by_user: admin)

        get admin_dashboard_index_path
        expect(response).to have_http_status(:success)
        expect(response.body).to include('09:00 - 17:00')
      end
    end
  end
end
