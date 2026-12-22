# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Admin::Members', type: :request do
  describe 'POST /admin/users' do
    let(:admin) { create(:user, :admin) }

    before do
      login_as(admin)
      @previous_route_host = Rails.application.routes.default_url_options[:host]
      @previous_mailer_host = ActionMailer::Base.default_url_options[:host]
      Rails.application.routes.default_url_options[:host] = 'www.example.com'
      ActionMailer::Base.default_url_options[:host] = 'www.example.com'
    end

    after do
      Rails.application.routes.default_url_options[:host] = @previous_route_host
      ActionMailer::Base.default_url_options[:host] = @previous_mailer_host
    end

    context 'when creating a brand new person' do
      let(:membership_type) { create(:membership_type, :circus, price_cents: 2500) }

      it 'creates the person only: a membership is sold at the front desk' do
        expect do
          post admin_members_path, params: {
            member: {
              create_membership: '1',
              membership_type_id: membership_type.id,
              payment_method: 'cash',
              system_role: 'volunteer',
              email_address: 'jane.doe@local.test',
              person: {
                first_name: 'Jane',
                last_name: 'Doe',
                birth_date: '1990-01-01',
                email: 'jane.doe@local.test',
                phone: '0600000000',
                newsletter_subscribed: '1'
              }
            }
          }
        end.to change(Person, :count).by(1)
                                     .and change(NewsletterSubscriber, :count).by(1)
                                     .and not_change(Membership, :count)
                                     .and not_change(Payment, :count)

        person = Person.order(:created_at).last
        expect(response).to redirect_to(admin_member_path(person))

        expect(person.user).to be_nil
      end
    end

    context 'when binding a web account to an existing person' do
      let(:person) { create(:person, email: 'existing@example.com') }

      it 'creates a user account and redirects to the person profile' do
        expect do
          post admin_members_path, params: {
            member: {
              person_id: person.id,
              create_web_account: '1',
              system_role: 'volunteer',
              email_address: 'existing@example.com'
            }
          }
        end.to change(User, :count).by(1)

        expect(response).to redirect_to(admin_member_path(person))
        expect(person.reload.user).to be_present
      end
    end

    context 'with invalid attributes' do
      it 're-renders the form with errors' do
        expect do
          post admin_members_path, params: {
            member: {
              person: {
                first_name: '',
                last_name: '',
                email: ''
              }
            }
          }
        end.not_to change(Person, :count)

        expect(response).to have_http_status(:unprocessable_content)
        expect(flash[:alert]).to start_with(
          I18n.t("admin.members.create.invalid_data_alert", details: "").rstrip
        )
      end

      it 'offers to confirm a namesake, keeping the minor box, then creates the person' do
        create(:person, first_name: 'Camille', last_name: 'Martin')
        member = { person: { first_name: 'Camille', last_name: 'Martin', birth_date: '', is_minor: '1' } }

        post admin_members_path, params: { member: member }
        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include('member[confirm_namesake]')
        expect(response.parsed_body.at_css('input[type=checkbox][name="member[person][is_minor]"]')['checked']).to be_present

        expect { post admin_members_path, params: { member: member.merge(confirm_namesake: '1') } }.to change(Person, :count).by(1)
        expect(Person.order(:id).last).to be_is_minor
      end

      it 'preserves the submitted values and the web account checkbox when re-rendering after a failure' do
        create(:person, email: 'deja-utilise@example.com')

        post admin_members_path, params: {
          member: {
            create_web_account: '1',
            person: {
              first_name: 'Camille',
              last_name: 'Martin',
              birth_date: '1990-01-01',
              email: 'deja-utilise@example.com'
            }
          }
        }

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include('value="Camille"')
        expect(response.body).to include('value="Martin"')
        expect(response.body).to include('value="deja-utilise@example.com"')
        expect(response.body).to match(/name="member\[create_web_account\]".*checked="checked"/)
      end
    end
  end

  describe 'GET /admin/users' do
    context 'when not authenticated' do
      it 'redirects to login' do
        get admin_members_path
        expect(response).to redirect_to(new_session_path)
      end
    end

    context 'when authenticated as no_role' do
      let(:user) { create(:user, system_role: :no_role) }

      before { login_as(user) }

      it 'redirects to root with alert' do
        get admin_members_path
        expect(response).to redirect_to(root_path)
        follow_redirect!
        expect(response.body).to include('accès')
      end
    end

    context 'when authenticated as admin' do
      let(:admin) { create(:user, :admin) }

      before { login_as(admin) }

      it 'returns http success' do
        get admin_members_path
        expect(response).to have_http_status(:success)
      end

      it 'displays list of people' do
        create(:person, first_name: 'Alice', last_name: 'Smith')
        create(:person, first_name: 'Bob', last_name: 'Jones')

        get admin_members_path
        expect(response.body).to include('Alice')
        expect(response.body).to include('Bob')
      end

      it 'filters by active status' do
        active_person = create(:person, deleted_at: nil)
        deleted_person = create(:person, deleted_at: Time.current)

        get admin_members_path
        expect(response.body).to include(active_person.first_name)
        expect(response.body).not_to include(deleted_person.first_name)
      end
    end
  end

  describe 'GET /admin/users/:id' do
    context 'when authenticated as admin' do
      let(:admin) { create(:user, :admin) }
      let(:person) { create(:person, first_name: 'John', last_name: 'Doe') }

      before { login_as(admin) }

      it 'shows person with user' do
        create(:user, person: person)

        get admin_member_path(person)
        expect(response).to have_http_status(:success)
        expect(response.body).to include('John')
        expect(response.body).to include('Doe')
      end

      it 'shows person without user' do
        get admin_member_path(person)
        expect(response).to have_http_status(:success)
        expect(response.body).to include('John')
        expect(response.body).to include(CGI.escapeHTML(I18n.t("admin.members.member_actions.invite_account")))
      end

      it "shows recent payments without dead-end 'Voir détails' link" do
        create(:payment, person: person, recorded_by: admin, total_cents: 5000, payment_method: 'cash')

        get admin_member_path(person)

        expect(response).to have_http_status(:success)
        expect(response.body).to include("/admin/payments?person_id=#{person.id}")
        expect(response.body).not_to include("Voir détails")
      end

      it 'redirects to members list when person does not exist' do
        get admin_member_path(0)
        expect(response).to redirect_to(admin_members_path)
      end

      it "shows a payment paid by someone else with a 'payé par' badge, showing 0€ and only the beneficiary's own line" do
        membership_type = create(:membership_type, category: :circus)
        create(:membership, person: person, membership_type: membership_type, status: :active)
        payer = create(:person, first_name: 'Alice', last_name: 'Payeuse')
        create(:membership, person: payer, membership_type: membership_type, status: :active)
        payer_formula = create(:contribution_formula, :annual, price_cents: 12_000)
        beneficiary_formula = create(:contribution_formula, :trimester, price_cents: 6_000)

        FrontDesk::Checkout.new(
          recorded_by: admin,
          payer_id: payer.id,
          items: [ { person_id: payer.id, contribution_formula_id: payer_formula.id },
                   { person_id: person.id, contribution_formula_id: beneficiary_formula.id } ]
        ).call

        get admin_member_path(person)

        expect(response).to have_http_status(:success)
        expect(response.body).to include('payé par Alice Payeuse')
        # Le paiement partagé totalise 180,00 € (120 € + 60 €), mais cette personne n'a rien
        # payé elle-même (Alice a tout réglé) : le montant affiché doit être 0, pas 180.
        expect(response.body).to include('0,00')
        expect(response.body).not_to include('180,00')
        # Sa fiche ne doit montrer que sa propre ligne (Trimestriel), pas l'achat d'Alice
        # pour elle-même (Annuel) dans la même transaction — ça ne la concerne pas.
        expect(response.body).to include('Cotisation Trimestriel')
        expect(response.body).not_to include('Cotisation Annuel')
      end
    end
  end

  describe 'PATCH /admin/members/:member_id/profile' do
    let(:admin) { create(:user, :admin) }

    before { login_as(admin) }

    context 'when targeting a person without user' do
      let(:target_person) { create(:person, first_name: 'Lucie', last_name: 'Martin', phone: '0102030405') }

      it 'updates person attributes' do
        patch admin_member_profile_path(target_person), params: {
          person: {
            first_name: 'Lucile',
            phone: '0606060606',
            newsletter_subscribed: '1'
          }
        }

        expect(response).to redirect_to(admin_member_path(target_person))
        expect(target_person.reload.first_name).to eq('Lucile')
        expect(target_person.phone).to eq('0606060606')
      end

      it 'returns validation errors when data invalid' do
        patch admin_member_profile_path(target_person), params: {
          person: {
            first_name: '',
            last_name: '',
            newsletter_subscribed: '0'
          }
        }

        expect(response).to have_http_status(:unprocessable_content)
        expect(target_person.reload.first_name).to eq('Lucie')
      end
    end

    context "when the newsletter param is omitted" do
      let(:target_person) { create(:person, first_name: "Mila", last_name: "Durand", email: "mila@example.com") }

      it "preserves newsletter subscription state" do
        subscriber = create(:newsletter_subscriber, person: target_person, email: target_person.email, subscribed: true)

        patch admin_member_profile_path(target_person), params: { person: { first_name: "Mila-Updated" } }

        expect(response).to redirect_to(admin_member_path(target_person))
        expect(target_person.reload.first_name).to eq("Mila-Updated")
        expect(subscriber.reload.subscribed?).to be(true)
      end
    end

    it "never changes the login email (web account fields are not permitted)" do
      target_user = create(:user, email_address: "kept@example.com")

      patch admin_member_profile_path(target_user.person), params: { person: { email_address: "changed@example.com" } }

      expect(target_user.reload.email_address).to eq("kept@example.com")
    end

    it "redirects the former edit_person URL to the profile form" do
      person = create(:person)

      get "/admin/members/#{person.id}/edit_person"

      expect(response).to redirect_to("/admin/members/#{person.id}/profile/edit")
    end

    it "redirects the usual edit URL to the profile form" do
      person = create(:person)

      get "/admin/members/#{person.id}/edit"

      expect(response).to redirect_to("/admin/members/#{person.id}/profile/edit")
    end
  end

  describe 'GET /admin/members/:id' do
    it 'shows the payment status in French' do
      payment = create(:payment, :with_membership_line, status: 'success')
      login_as(create(:user, :admin))

      get admin_member_path(payment.person)

      expect(response.body).to include('Réussi')
      expect(response.body).not_to include('Success')
    end
  end

  describe 'POST /admin/users/:id/restore' do
    it 'shows the restore form to a super admin only' do
      closed = create(:user, deleted_at: 1.day.ago, deleted: true)

      login_as(create(:user, :admin))
      get admin_member_path(closed.person)
      expect(response.body).not_to include(restore_admin_member_path(closed.person))

      login_as(create(:user, :super_admin))
      get admin_member_path(closed.person)
      expect(response.body).to include(restore_admin_member_path(closed.person))
      expect(response.body).not_to include('name="email_address"')
    end

    context 'when authenticated as super_admin' do
      let(:super_admin) { create(:user, :super_admin) }
      let(:deleted_user) { create(:user, deleted_at: 1.day.ago, deleted: true) }

      before { login_as(super_admin) }

      it 'restores the user' do
        expect do
          post restore_admin_member_path(deleted_user)
        end.to change { deleted_user.reload.deleted_at }.from(Time).to(nil)

        deleted_user.reload
        expect(deleted_user.deleted_at).to be_nil
      end

      it 'redirects to users list with notice' do
        post restore_admin_member_path(deleted_user)
        expect(response).to redirect_to(admin_member_path(deleted_user.person))
        follow_redirect!
        expect(response.body).to include('restauré')
      end

      it 'brings an archived person back, with its web account' do
        user = create(:user)
        Accounts::Deleter.new(person_id: user.person_id, deleted_by_id: super_admin.id, reason: 'spec').call

        get admin_members_path
        expect(response.body).not_to include(admin_member_path(user.person))
        get admin_members_path(filter: 'archived')
        expect(response.body).to include(admin_member_path(user.person))
        get admin_member_path(user.person)
        expect(response.body).to include('Fiche archivée le', restore_admin_member_path(user.person))

        post restore_admin_member_path(user.person)

        expect(user.person.reload).not_to be_archived
        expect(user.reload).not_to be_deleted
        expect(JournalEntry.last).to have_attributes(event: 'person.restored', person: user.person, actor: super_admin)
      end

      it 'brings back an archived person who has no web account' do
        person = create(:person)
        person.archive!

        post restore_admin_member_path(person)

        expect(person.reload).not_to be_archived
      end
    end

    context 'when authenticated as admin (not super)' do
      let(:admin) { create(:user, :admin) }
      let(:deleted_user) { create(:user, deleted_at: 1.day.ago, deleted: true) }

      before { login_as(admin) }

      it 'does not allow restoration' do
        expect do
          post restore_admin_member_path(deleted_user)
        end.not_to(change { deleted_user.reload.deleted_at })

        expect(response).to redirect_to(admin_dashboard_index_path)
        follow_redirect!
        # CGI.escapeHTML : le flash est rendu échappé (apostrophe -> &#39;)
        expect(response.body).to include(CGI.escapeHTML(I18n.t('admin.base.unauthorized_alert')))
      end
    end
  end

  describe 'DELETE /admin/users/:id' do
    context 'when authenticated as super_admin' do
      let(:super_admin) { create(:user, :super_admin) }
      let(:regular_person) { create(:person) }

      before { login_as(super_admin) }

      it 'archives the person' do
        delete admin_member_path(regular_person)
        follow_redirect! if response.redirect?

        expect(regular_person.reload.deleted_at).to be_present
      end
    end
  end

  describe 'DELETE /admin/users/:id (person identifier)' do
    let(:admin) { create(:user, :admin) }

    before { login_as(admin) }

    it 'archives the person via Accounts::Deleter' do
      person = create(:person)

      expect do
        delete admin_member_path(person)
      end.to change { person.reload.deleted_at.present? }.from(false).to(true)

      expect(response).to redirect_to(admin_members_path)
    end

    it 'prevents deletion if financial data exists' do
      person = create(:person)
      create(:membership, person: person)

      expect do
        delete admin_member_path(person)
      end.not_to(change { person.reload.deleted_at })

      follow_redirect!
      expect(response.body).to include('Impossible de supprimer cette personne')
    end
  end
end
