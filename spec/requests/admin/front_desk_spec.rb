# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin front desk", type: :request do
  let(:volunteer) { create(:user, :volunteer, person: create(:person)) }
  let(:circus) { create(:membership_type, :circus, price_cents: 1000) }
  let(:pack10) { create(:contribution_formula, :pack10, membership_type: circus, price_cents: 7000) }
  let(:person) { create(:person, first_name: "Lola", last_name: "Trapeze") }
  let(:turbo_stream) { { "Accept" => "text/vnd.turbo-stream.html" } }

  describe "access" do
    it "is open to volunteers (sales.record)" do
      login_as(volunteer)

      get admin_front_desk_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(I18n.t("admin.front_desks.show.title"))
      expect(response.body).to include('data-front-desk-cart-add-error-value=')
    end

    it "is closed to accounts without a staff role" do
      login_as(create(:user, person: create(:person)))

      get admin_front_desk_path

      expect(response).to have_http_status(:redirect)
    end

    it "preloads the member when opened from the member page" do
      login_as(volunteer)

      get admin_front_desk_path(person_id: person.id)

      expect(response.body).to include(%(data-front-desk-cart-initial-person-id-value="#{person.id}"))
    end

    it "lets volunteers offer, and says that a contribution needs an admin" do
      login_as(volunteer)

      get admin_front_desk_path

      expect(response.body).to include('value="offered"', I18n.t("admin.front_desks.show.offer_hint"))
    end
  end

  context "when signed in as a volunteer" do
    before { login_as(volunteer) }

    it "finds people by name, excluding those already in the cart" do
      person
      other = create(:person, first_name: "Lola", last_name: "Jongle")

      get admin_front_desk_people_path(q: "Lol", exclude_ids: [ other.id ])

      expect(response.body).to include(person.full_name)
      expect(response.body).not_to include(other.full_name)
    end

    it "finds people by first and last name, and shows the number that tells namesakes apart" do
      person.update!(member_number: "26C042")

      get admin_front_desk_people_path(q: "lola trap")

      expect(response.body).to include(person.full_name, "26C042")
    end

    it "says when more people match than the list shows" do
      create_list(:person, 11, last_name: "Martin")

      get admin_front_desk_people_path(q: "Martin")

      expect(response.body.scan("front-desk-cart#add").size).to eq(10)
      expect(CGI.unescapeHTML(response.body)).to include(I18n.t("admin.front_desk.people.index.more_results", count: 10))
    end

    it "renders a cart row offering what the person can buy" do
      circus
      pack10

      get admin_front_desk_person_path(person)

      expect(response.body).to include("front_desk_cart_row_#{person.id}")
      expect(response.body).to include(I18n.t("admin.front_desk.cart_row.kinds.new"))
      expect(response.body).to include(pack10.name)
    end

    describe "quick person record" do
      it "prefills the form from the search and the payer" do
        get new_admin_front_desk_person_path(q: "Lola Trapeze", payer_id: person.id)

        expect(response.body).to include('value="Lola"', 'value="Trapeze"', %(value="#{person.full_name}"))
      end

      it "creates the person and appends them to the cart" do
        expect do
          post admin_front_desk_people_path, headers: turbo_stream,
               params: { quick_person: { first_name: "Nina", last_name: "Fil", birth_date: "1995-03-02", phone: "0612345678" } }
        end.to change(Person, :count).by(1)

        expect(response.body).to include('action="append"', 'target="front_desk_cart_rows"', "Nina Fil")
      end

      it "emails the activation link to an adult with an email when the box stays checked" do
        expect do
          post admin_front_desk_people_path, headers: turbo_stream,
               params: { quick_person: { first_name: "Lou", last_name: "Fil", birth_date: "1990-01-01", email: "lou@example.test",
                                         invite_account: "1" } }
        end.to have_enqueued_mail(AccountActivationMailer, :invite)

        expect(Person.find_by!(email: "lou@example.test").account_invitation_sent_at).to be_present
      end

      it "sends nothing when the box is unchecked or the person is a minor" do
        expect do
          post admin_front_desk_people_path, headers: turbo_stream,
               params: { quick_person: { first_name: "Lou", last_name: "Fil", birth_date: "1990-01-01", email: "lou@example.test",
                                         invite_account: "0" } }
          post admin_front_desk_people_path, headers: turbo_stream,
               params: { quick_person: { first_name: "Zoé", last_name: "Fil", birth_date: 12.years.ago.to_date.iso8601, email: "zoe@example.test",
                                         emergency_contact_name: "Lou Fil", emergency_contact_phone: "0612345670", invite_account: "1" } }
        end.not_to have_enqueued_mail(AccountActivationMailer, :invite)
      end

      it "re-renders the form with its errors when the last name is missing" do
        expect do
          post admin_front_desk_people_path, params: { quick_person: { first_name: "Tom", last_name: "", birth_date: "" } }
        end.not_to change(Person, :count)

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include('value="Tom"')
      end

      it "offers to confirm a namesake, then creates the person" do
        create(:person, first_name: "Tom", last_name: "Fil")
        attributes = { first_name: "Tom", last_name: "Fil", birth_date: "" }

        post admin_front_desk_people_path, params: { quick_person: attributes }
        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include("quick_person[confirm_namesake]")

        expect do
          post admin_front_desk_people_path, headers: turbo_stream, params: { quick_person: attributes.merge(confirm_namesake: "1") }
        end.to change(Person, :count).by(1)
      end
    end

    describe "POST /admin/front_desk/checkout" do
      def checkout(items:, **extra)
        post admin_front_desk_checkout_path, headers: turbo_stream,
             params: { checkout: { payer_id: person.id, payment_method: "card", items: items, **extra } }
      end

      it "records the visit and renders the summary" do
        expect do
          checkout(items: { person.id.to_s => { person_id: person.id, membership_type_id: circus.id,
                                                contribution_formula_id: pack10.id, check_in: "1" } },
                   donation_euros: "5,50")
        end.to change(Payment, :count).by(1)

        payment = Payment.last
        expect(payment).to have_attributes(person_id: person.id, total_cents: 1000 + 7000 + 550, payment_method: "card", recorded_by_id: volunteer.id)
        expect(person.attendances.where(date: Date.current)).to exist
        expect(response.body).to include(I18n.t("admin.front_desk.checkouts.summary.title"))
      end

      it "links the summary to the donation payment of an offered sale" do
        login_as(create(:user, :admin, person: create(:person)))

        checkout(items: { person.id.to_s => { person_id: person.id, membership_type_id: circus.id } },
                 payment_method: "offered", offer_reason: "Bénévole", donation_euros: "5", donation_payment_method: "cheque")

        donation = Payment.find_by!(payment_method: "cheque")
        expect(donation.total_cents).to eq(500)
        expect(response.body).to include("payment_row_#{donation.id}")
      end

      it "checks in a member who has nothing to pay" do
        member = create(:person, :with_circus_membership)
        create(:contribution, person: member, contribution_formula: pack10, sessions_remaining: 4)

        expect do
          checkout(payer_id: member.id, items: { member.id.to_s => { person_id: member.id, check_in: "1" } })
        end.not_to change(Payment, :count)

        expect(response).to have_http_status(:ok)
        expect(member.attendances.where(date: Date.current)).to exist
        expect(response.body).to include(I18n.t("admin.front_desk.checkouts.summary.title"), 'action="remove"')
      end

      it "completes the record of a minor while selling a Circus membership" do
        child = create(:person, birth_date: 9.years.ago, emergency_contact_name: nil, emergency_contact_phone: nil)

        checkout(payer_id: child.id, items: { child.id.to_s => { person_id: child.id, membership_type_id: circus.id,
                                                                 emergency_contact_name: "Lou Fil", emergency_contact_phone: "0612345670" } })

        expect(child.reload).to have_attributes(emergency_contact_name: "Lou Fil", emergency_contact_phone: "0612345670")
        expect(child.current_membership.membership_type).to eq(circus)
      end

      it "shows the error and sells nothing when the cart is refused" do
        expect do
          checkout(items: { person.id.to_s => { person_id: person.id, contribution_formula_id: pack10.id } })
        end.not_to change(Payment, :count)

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include("front_desk_errors")
      end
    end
  end
end
