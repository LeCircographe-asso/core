# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Admin::Memberships', type: :request do
  # Les ventes se font à l'accueil (FrontDesk::Checkout) : les anciennes adresses y mènent.
  it 'sends the former sale pages to the front desk, with the person already chosen' do
    login_as(create(:user, :volunteer))
    person = create(:person)

    [ "/admin/members/#{person.id}/membership/new", "/admin/contributions/new?person_id=#{person.id}" ].each do |former|
      get former
      expect(response).to redirect_to(admin_front_desk_path(person_id: person.id))
      follow_redirect!
      expect(response.body).to include(%(data-front-desk-cart-initial-person-id-value="#{person.id}"))
    end

    get "/admin/members/#{person.id}/membership"
    expect(response).to redirect_to(admin_member_path(person, anchor: 'membership'))
  end

  describe 'PATCH /admin/members/:member_id/membership' do
    context 'when authenticated as admin' do
      let(:admin) { create(:user, :admin) }
      let(:person) { create(:person) }
      let(:membership_type) { create(:membership_type) }
      let!(:membership) { create(:membership, person: person, membership_type: membership_type, status: :active) }

      before { login_as(admin) }

      context 'with valid params' do
        it 'updates the membership' do
          new_type = create(:membership_type)

          patch admin_member_membership_path(person), params: {
            membership: {
              membership_type_id: new_type.id
            }
          }

          membership.reload
          expect(membership.membership_type_id).to eq(new_type.id)
        end

        it 'redirects with success notice' do
          new_type = create(:membership_type)

          patch admin_member_membership_path(person), params: {
            membership: {
              membership_type_id: new_type.id
            }
          }

          expect(response).to redirect_to(admin_member_path(person))
        end
      end

      context 'with invalid params' do
        it 'redirects back to the edit page of the same person' do
          # The route carries the member id. Give the person a second, newer
          # membership so a membership id can never be mistaken for it.
          membership.update!(status: :expired)
          current = create(:membership, person: person, membership_type: membership_type, status: :active)
          expect(current.id).not_to eq(person.id)

          patch admin_member_membership_path(person), params: { membership: { membership_type_id: '' } }

          expect(response).to redirect_to(admin_member_path(person))
        end
      end

      context 'without an ongoing membership' do
        let(:person_without_membership) { create(:person, :without_membership) }

        it 'redirects to the member page instead of crashing' do
          patch admin_member_membership_path(person_without_membership), params: { membership: { membership_type_id: membership_type.id } }

          expect(response).to redirect_to(admin_member_path(person_without_membership))
          expect(flash[:alert]).to eq(I18n.t("admin.memberships.no_current_membership_alert"))
        end
      end
    end
  end

  describe 'DELETE /admin/members/:member_id/membership' do
    context 'when authenticated as admin' do
      let(:admin) { create(:user, :admin) }
      let(:person) { create(:person) }
      let(:membership_type) { create(:membership_type) }
      let!(:membership) { create(:membership, person: person, membership_type: membership_type, status: :active) }

      before { login_as(admin) }

      it 'marks membership as inactive' do
        expect do
          delete admin_member_membership_path(person)
        end.to change { membership.reload.status }.from('active').to('inactive')
      end

      it 'does not delete the membership' do
        expect do
          delete admin_member_membership_path(person)
        end.not_to(change { Membership.count })
      end

      it 'redirects with success notice' do
        delete admin_member_membership_path(person)
        expect(response).to redirect_to(admin_member_path(person))
      end
    end
  end

  describe 'correcting from the member page' do
    let(:person) { create(:person, :without_membership) }
    let!(:membership) { create(:membership, :active, :current, person: person) }
    let(:turbo) { { 'Accept' => Mime[:turbo_stream].to_s } }
    let(:button) { %(data-modal-open="#{Admin::Members::MembershipCorrectionComponent::DIALOG_ID}") }

    it 'is offered to those who may correct a membership, for an ongoing one only' do
      login_as(create(:user, :volunteer))
      get admin_member_path(person)
      expect(response.body).not_to include(button)

      login_as(create(:user, :admin))
      get admin_member_path(person)
      expect(response.body).to include(button)

      membership.update!(status: :inactive)
      get admin_member_path(person)
      expect(response.body).not_to include(button)
      expect(response.body).to include(I18n.t('admin.memberships.stopped'))
    end

    it 'leads to the payment when there is one' do
      login_as(create(:user, :admin))
      payment = create(:payment, person: person)
      create(:payment_line, payment: payment, item: membership)

      get admin_member_path(person)

      expect(response.body).to include(admin_payments_path(person_id: person.id, anchor: "payment_row_#{payment.id}"), I18n.t('admin.memberships.correction.see_payment'))
    end

    it 'keeps the modal open with the error and the typed dates' do
      login_as(create(:user, :admin))

      patch admin_member_membership_path(person), headers: turbo, params: {
        membership: { membership_type_id: membership.membership_type_id, started_at: membership.started_at, ended_at: Date.yesterday }
      }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include(%(target="#{Admin::Members::MembershipCorrectionComponent::CONTENT_ID}"))
      expect(response.body).to include(CGI.escapeHTML(I18n.t('services.errors.membership_correction.dates')), %(value="#{Date.yesterday}"))
    end

    it 'reloads the page in place once corrected' do
      login_as(create(:user, :admin))

      patch admin_member_membership_path(person), headers: turbo, params: {
        membership: { membership_type_id: membership.membership_type_id, started_at: membership.started_at, ended_at: Date.current + 3.months }
      }

      expect(response.body).to include('action="refresh"')
      expect(flash[:notice]).to eq(I18n.t('admin.memberships.update.success'))
      expect(membership.reload.ended_at).to eq(Date.current + 3.months)
    end

    it 'says the new member number when the corrected type changes it' do
      login_as(create(:user, :admin))
      year = membership.started_at.year.to_s.last(2) # can be last year: the number follows the start date
      membership.update!(membership_type: create(:membership_type, :basic))
      person.update!(member_number: "#{year}U901")

      patch admin_member_membership_path(person), headers: turbo, params: {
        membership: { membership_type_id: create(:membership_type, :circus).id, started_at: membership.started_at, ended_at: membership.ended_at }
      }

      new_number = person.reload.member_number
      expect(new_number).to match(/\A#{year}C\d{3}\z/)
      expect(flash[:notice]).to eq(I18n.t('admin.memberships.update.success_new_number', number: new_number))
    end

    it 'refuses a volunteer' do
      login_as(create(:user, :volunteer))

      delete admin_member_membership_path(person), headers: turbo

      expect(response).to redirect_to(admin_dashboard_index_path)
      expect(membership.reload).to be_active
    end
  end
end
