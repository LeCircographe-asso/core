# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Admin::Events', type: :request do
  describe 'GET /admin/events' do
    context 'when not authenticated' do
      it 'redirects to login' do
        get admin_events_path
        expect(response).to redirect_to(new_session_path)
      end
    end

    context 'when authenticated as no_role' do
      let(:user) { create(:user, system_role: :no_role) }

      before { login_as(user) }

      it 'redirects to root with alert' do
        get admin_events_path
        expect(response).to redirect_to(root_path)
      end
    end

    context 'when authenticated as volunteer' do
      let(:volunteer) { create(:user, :volunteer) }

      before { login_as(volunteer) }

      it 'returns http success' do
        get admin_events_path
        expect(response).to have_http_status(:success)
      end
    end

    context 'when authenticated as admin' do
      let(:admin) { create(:user, :admin) }

      before { login_as(admin) }

      it 'returns http success' do
        get admin_events_path
        expect(response).to have_http_status(:success)
      end

      it 'displays list of events' do
        create(:event, name: 'Event 1', date: Date.tomorrow)
        create(:event, name: 'Event 2', date: Date.tomorrow)

        get admin_events_path
        expect(response.body).to include('Event 1')
        expect(response.body).to include('Event 2')
      end
    end
  end

  describe 'GET /admin/events/new' do
    let(:admin) { create(:user, :admin) }

    before { login_as(admin) }

    it 'returns http success' do
      get new_admin_event_path
      expect(response).to have_http_status(:success)
    end
  end

  describe 'POST /admin/events' do
    let(:admin) { create(:user, :admin) }

    before { login_as(admin) }

    context 'with valid attributes' do
      it 'creates an event' do
        expect do
          post admin_events_path, params: {
            event: {
              name: 'Test Event',
              date: Date.tomorrow,
              location: 'Test Location',
              category: 'workshop',
              summary: 'Short hook',
              description: '<p>Full programme</p>',
              price_euros: '10',
              reduced_price_euros: '7,50',
              capacity: '30',
              ticketing_url: 'https://www.helloasso.com/associations/circographe/evenements/test'
            }
          }
        end.to change { Event.count }.by(1)
      end

      it 'sets creator_id to current user' do
        post admin_events_path, params: {
          event: {
            name: 'Test Event',
            date: Date.tomorrow,
            location: 'Test Location'
          }
        }

        event = Event.last
        expect(event.creator_id).to eq(admin.id)
      end

      it 'redirects to events index with success notice' do
        post admin_events_path, params: {
          event: {
            name: 'Test Event',
            date: Date.tomorrow,
            location: 'Test Location'
          }
        }

        expect(response).to redirect_to(admin_events_path)
      end

      it 'stores the structured details and keeps the event as a draft' do
        post admin_events_path, params: {
          event: { name: 'Test Event', date: 1.day.from_now.change(hour: 20), category: 'workshop', summary: 'Short hook',
                   description: '<p>Full programme</p>', price_euros: '10', reduced_price_euros: '7,50', capacity: '30',
                   ticketing_url: 'https://www.helloasso.com/associations/circographe/evenements/test',
                   image: Rack::Test::UploadedFile.new(Rails.root.join('app/assets/images/lelieu1.webp'), 'image/webp') }
        }

        expect(Event.last).to have_attributes(status: 'draft', category: 'workshop', summary: 'Short hook', price_cents: 1000,
                                              reduced_price_cents: 750, capacity: 30, creator: admin)
        expect(Event.last.description.to_plain_text).to eq('Full programme')
        expect(Event.last.image).to be_attached
      end

      it 're-renders the form for an http ticketing link' do
        expect do
          post admin_events_path, params: { event: { name: 'Test Event', date: Date.tomorrow, ticketing_url: 'http://example.org' } }
        end.not_to change(Event, :count)

        expect(response).to have_http_status(:unprocessable_content)
      end
    end
  end

  describe 'GET /admin/events/:id/edit' do
    let(:admin) { create(:user, :admin) }
    let(:event) { create(:event, creator: admin) }

    before { login_as(admin) }

    it 'returns http success' do
      get edit_admin_event_path(event)
      expect(response).to have_http_status(:success)
    end
  end

  describe 'PATCH /admin/events/:id' do
    let(:admin) { create(:user, :admin) }
    let(:event) { create(:event, creator: admin, name: 'Original Name') }

    before { login_as(admin) }

    context 'with valid attributes' do
      it 'updates the event' do
        patch admin_event_path(event), params: {
          event: {
            name: 'Updated Name',
            location: 'New Location'
          }
        }

        event.reload
        expect(event.name).to eq('Updated Name')
      end

      it 'redirects to event show page with success notice' do
        patch admin_event_path(event), params: {
          event: {
            name: 'Updated Name'
          }
        }

        expect(response).to redirect_to(event_path(event))
      end

      it 'publishes the event' do
        patch admin_event_path(event), params: {
          event: { status: 'published' }
        }

        expect(event.reload).to have_attributes(status: 'published')
      end
    end
  end
end
