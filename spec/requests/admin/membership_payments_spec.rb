# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin::Memberships::Payments", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:admin) { create(:user, :admin) }
  let(:person) { create(:person, notes: "7 € payés, moyen inconnu") }
  let(:type) { create(:membership_type, category: :circus, name: "Adhésion", price_cents: 700, effective_until: nil) }
  let!(:membership) do
    create(:membership, person:, membership_type: type, started_at: Date.new(2026, 3, 27), ended_at: Date.new(2027, 3, 27), created_at: Date.new(2026, 2, 23))
  end

  around { |example| travel_to(Time.zone.local(2026, 12, 16, 12)) { example.run } }

  def record(**values)
    post admin_membership_payment_path(membership), params: { payment: { amount_euros: "7", payment_method: "card", paid_on: "2026-02-23" }.merge(values) }
  end

  context "when signed in as an admin" do
    before { login_as(admin) }

    it "is offered on the member page and on the review list, until the payment is recorded" do
      link = %(href="#{new_admin_membership_payment_path(membership)}")
      [ admin_member_path(person), admin_health_reports_path ].each do |page|
        get page
        expect(response.body).to include(link)
      end

      record
      [ admin_member_path(person), admin_health_reports_path ].each do |page|
        get page
        expect(response.body).not_to include(link)
      end
    end

    it "shows what is known and leaves the rest empty" do
      ImportRow.create!(import_run: create_import_run(import_csv(import_csv_line), user: admin), line_number: 97, person:, status: :attached,
                        data: { "amount" => "7", "payment_method" => "Autre", "payment_date" => "2026-02-23" })

      get new_admin_membership_payment_path(membership)

      page = Nokogiri::HTML5(response.body)
      expect(page.text).to include("7 € payés, moyen inconnu", "moyen « Autre »")
      expect(page.at_css("#payment_amount_euros")["value"]).to eq("7,00")
      expect(page.at_css("#payment_paid_on")["value"]).to eq("2026-02-23")
      expect(page.at_css("#payment_payment_method option[selected]")).to be_nil
    end

    it "records the payment on its real date, with its line and who recorded it" do
      expect { record(amount_euros: "7,50", payment_method: "unknown", notes: "Cahier de mars") }.to change(Payment, :count).by(1)

      payment = Payment.last
      expect(response).to redirect_to(admin_payments_path(person_id: person.id))
      expect(payment).to have_attributes(person:, total_cents: 750, payment_method: "unknown", status: "success", recorded_by: admin, notes: "Cahier de mars")
      expect(payment.created_at.to_date).to eq(Date.new(2026, 2, 23))
      expect(payment.payment_lines.sole).to have_attributes(item: membership, amount_cents: 750)
      expect(Payment.received.sum(:total_cents)).to eq(750)

      get admin_payments_path(person_id: person.id)
      expect(response.body).to include("Moyen inconnu")
    end

    it "records an offered membership at zero, with its reason" do
      record(amount_euros: "", payment_method: "offered")
      expect(response).to have_http_status(:unprocessable_content)
      expect(Payment.count).to eq(0)

      record(amount_euros: "7", payment_method: "offered", offer_reason: "Bénévole")
      expect(Payment.last).to have_attributes(payment_method: "offered", total_cents: 0, offer_reason: "Bénévole")
    end

    it "refuses a missing amount, a missing method and an impossible date, and keeps what was typed" do
      [ { amount_euros: "" }, { amount_euros: "-7" }, { payment_method: "" }, { paid_on: "" }, { paid_on: "2021-02-23" }, { paid_on: "2026-12-17" } ].each do |wrong|
        record(notes: "Cahier de mars", **wrong)
        expect(response).to have_http_status(:unprocessable_content), wrong.inspect
        expect(response.body).to include("Cahier de mars")
      end
      expect(Payment.count).to eq(0)
    end

    it "records one payment only, and not over a cancelled one" do
      2.times { record }
      expect(Payment.count).to eq(1)
      expect(flash[:alert]).to include("a déjà un paiement")

      Payment.last.update!(status: :cancel)
      get new_admin_membership_payment_path(membership)
      expect(response).to redirect_to(admin_payments_path(person_id: person.id))
    end
  end

  it "stays closed to volunteers, who do not see the link either" do
    login_as(create(:user, :volunteer))

    get admin_member_path(person)
    expect(response.body).not_to include(new_admin_membership_payment_path(membership))

    record
    expect(response).to redirect_to(admin_dashboard_index_path)
    expect(Payment.count).to eq(0)
  end
end
