# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Sessions', type: :request do
  describe 'GET /sessions/new' do
    context 'when not authenticated' do
      it 'returns http success' do
        get new_session_path
        expect(response).to have_http_status(:success)
      end
    end

    context 'when authenticated' do
      let(:user) { create(:user) }

      before { login_as(user) }

      it 'redirects to root' do
        get new_session_path
        expect(response).to redirect_to(root_path)
      end
    end
  end

  # A session that expires inside a Turbo Frame: the page reloads itself in full, with its message.
  it 'reloads as a full page from a Turbo Frame and keeps the message for that second load' do
    frame = { 'Turbo-Frame' => ProfileSectionDomIds::ACCOUNT_SECTION }
    post passwords_path, params: { email_address: 'personne@example.com' }, headers: frame
    get new_session_path, headers: frame
    expect(response.body).to include('turbo-visit-control')

    get new_session_path
    expect(response.body).not_to include('turbo-visit-control')
    expect(response.body).to include(CGI.escapeHTML(I18n.t('passwords.create.reset_instructions_sent_generic')))
  end

  describe 'POST /sessions' do
    let(:user) { create(:user, password: 'piste-aux-etoiles-42') }

    context 'when already authenticated' do
      before { login_as(user) }

      it 'redirects to root without treating as failed login' do
        post session_path, params: {
          email_address: 'other@example.com',
          password: 'wrongpassword'
        }

        expect(response).to redirect_to(root_path)
        follow_redirect!
        expect(response.body).to include(I18n.t('sessions.already_signed_in_notice'))
      end
    end

    context 'with valid credentials' do
      it 'creates a session' do
        expect do
          post session_path, params: {
            email_address: user.email_address,
            password: 'piste-aux-etoiles-42'
          }
        end.to change { Session.count }.by(1)
      end

      it 'sets the session cookie' do
        post session_path, params: {
          email_address: user.email_address,
          password: 'piste-aux-etoiles-42'
        }

        cookie_header = response.headers['Set-Cookie']
        expect(cookie_header).to be_present
        raw_cookies = cookie_header.is_a?(Array) ? cookie_header.join("\n") : cookie_header.to_s
        expect(raw_cookies).to include("session_id=")
      end

      it 'redirects a member to their space with success notice' do
        post session_path, params: {
          email_address: user.email_address,
          password: 'piste-aux-etoiles-42'
        }

        expect(response).to redirect_to(user_path)
        expect(flash[:notice]).to eq(I18n.t('sessions.create.login_success_notice'))
      end

      # Decision of 2026-12-22: without a page to come back to, the team lands on its own space too.
      it 'redirects staff to their own space, like a member' do
        staff = create(:user, :volunteer, password: 'piste-aux-etoiles-42')

        post session_path, params: { email_address: staff.email_address, password: 'piste-aux-etoiles-42' }

        expect(response).to redirect_to(user_path)
      end

      it 'redirects to return_to url if present' do
        get admin_members_path # Simulate protected page
        follow_redirect! # Get redirected to login

        post session_path, params: {
          email_address: user.email_address,
          password: 'piste-aux-etoiles-42'
        }

        expect(response).to redirect_to(admin_members_path)
      end
    end

    context 'with invalid credentials' do
      it 'does not create a session' do
        expect do
          post session_path, params: {
            email_address: user.email_address,
            password: 'wrongpassword'
          }
        end.not_to(change { Session.count })
      end

      it 'fills the email in again, once' do
        post session_path, params: { email_address: user.email_address, password: 'wrongpassword' }
        follow_redirect!
        expect(response.body).to include(%(value="#{user.email_address}"))

        get new_session_path
        expect(response.body).not_to include(user.email_address)
      end

      it 'redirects with error message' do
        post session_path, params: {
          email_address: user.email_address,
          password: 'wrongpassword'
        }

        expect(response).to redirect_to(new_session_path)
        follow_redirect!
        expect(response.body).to include('invalide')
      end
    end

    context 'with non-existent email' do
      it 'does not create a session' do
        expect do
          post session_path, params: {
            email_address: 'nonexistent@example.com',
            password: 'piste-aux-etoiles-42'
          }
        end.not_to(change { Session.count })
      end

      it 'redirects with error message' do
        post session_path, params: {
          email_address: 'nonexistent@example.com',
          password: 'piste-aux-etoiles-42'
        }

        expect(response).to redirect_to(new_session_path)
      end
    end

    context 'rate limiting' do
      it 'allows 10 requests within 3 minutes' do
        10.times do
          post session_path, params: {
            email_address: 'test@example.com',
            password: 'wrongpassword'
          }
        end

        expect(response).to redirect_to(new_session_path)
      end

      it 'blocks after 10 requests' do
        11.times do |_i|
          post session_path, params: {
            email_address: 'test@example.com',
            password: 'wrongpassword'
          }
        end

        expect(response).to redirect_to(new_session_url)
        follow_redirect!
        expect(response.body).to include(I18n.t("sessions.rate_limited_alert"))
      end
    end
  end

  describe 'DELETE /sessions' do
    context 'when authenticated' do
      let(:user) { create(:user) }
      let(:session) { user.sessions.create!(user_agent: 'Test', ip_address: '127.0.0.1') }

      before do
        login_as(user)
        @current_session = session
        Current.session = session
      end

      it 'destroys the session' do
        expect do
          delete session_path
        end.to change { Session.where(id: session.id).count }.by(-1)
      end

      it 'redirects to root with success notice' do
        delete session_path
        expect(response).to redirect_to(root_path)
        follow_redirect!
        expect(response.body).to include('Déconnecté')
      end
    end

    context 'when not authenticated' do
      it "still redirects (doesn't crash)" do
        delete session_path
        expect(response).to redirect_to(new_session_path)
      end
    end
  end
end
