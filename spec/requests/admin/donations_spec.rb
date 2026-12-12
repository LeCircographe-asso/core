# frozen_string_literal: true

require "rails_helper"

# A donation is recorded at the front desk (FrontDesk::Checkout), like every other sale.
RSpec.describe "Admin donations", type: :request do
  let(:admin) { create(:user, :admin) }
  let(:person) { create(:person, first_name: "Ada", last_name: "Lovelace") }

  before { login_as(admin) }

  def donate(euros:, **checkout)
    post admin_front_desk_checkout_path, headers: { "Accept" => "text/vnd.turbo-stream.html" }, params: {
      checkout: { payer_id: person.id, payment_method: "cash", donation_euros: euros,
                  items: { person.id => { person_id: person.id, check_in: "0" } } }.merge(checkout)
    }
  end

  it "starts from the member page, with the person in the cart and the donation first" do
    get admin_member_path(person)
    link = Nokogiri::HTML(response.body).at_xpath("//a[normalize-space()='#{I18n.t("admin.members.member_actions.make_donation")}']")
    expect(link["href"]).to eq(admin_front_desk_path(person_id: person.id, donation: 1))

    get link["href"]
    desk = Nokogiri::HTML(response.body).at_css("#front_desk")
    expect(desk["data-front-desk-cart-initial-person-id-value"]).to eq(person.id.to_s)
    expect(desk["data-front-desk-cart-initial-donation-value"]).to eq("true")

    get admin_front_desk_path(person_id: person.id)
    expect(Nokogiri::HTML(response.body).at_css("#front_desk")["data-front-desk-cart-initial-donation-value"]).to eq("false")
  end

  it "records the donation alone, without an attendance, with the chosen payment method" do
    expect { donate(euros: "12.50", payment_method: "card") }.to change(Payment, :count).by(1).and(not_change(Attendance, :count))

    payment = Payment.last
    expect(payment).to have_attributes(person: person, recorded_by: admin, total_cents: 1250, payment_method: "card")
    expect(payment.payment_lines.sole).to have_attributes(item_type: "Donation", amount_cents: 1250, person_id: person.id)
    expect(response.body).to include(CGI.escapeHTML(admin_payments_path(person_id: person.id, anchor: "payment_row_#{payment.id}")))
  end

  it "sends the former addresses to the front desk" do
    [ "/admin/donations", "/admin/donations/new" ].each do |former_path|
      get former_path, params: { person_id: person.id }
      expect(response).to redirect_to(admin_front_desk_path(donation: 1, person_id: person.id))
    end
  end
end
