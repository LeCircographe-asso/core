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

    it "hides the offered payment method from volunteers" do
      login_as(volunteer)

      get admin_front_desk_path

      expect(response.body).not_to include('value="offered"')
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

    it "renders a cart row offering what the person can buy" do
      circus
      pack10

      get admin_front_desk_person_path(person)

      expect(response.body).to include("front_desk_cart_row_#{person.id}")
      expect(response.body).to include(I18n.t("admin.front_desk.cart_row.kinds.new"))
      expect(response.body).to include(pack10.name)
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
