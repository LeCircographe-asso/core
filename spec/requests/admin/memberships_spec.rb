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
end
