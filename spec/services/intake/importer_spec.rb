# frozen_string_literal: true

require "rails_helper"

RSpec.describe Intake::Importer do
  include ActiveSupport::Testing::TimeHelpers

  let!(:circus) { create(:membership_type, :circus, price_cents: 1000) }
  let!(:basic) { create(:membership_type, :basic, price_cents: 100) }

  before { travel_to Time.zone.local(2026, 12, 20, 12) }

  def ready(number = "330", **fields) = intake_form(number, status: "ok", **fields)

  def import(*forms, **options) = described_class.new(forms, **options).call

  def counts = [ Person, Membership, Contribution, Attendance, Payment, MemberNumberHistory ].map(&:count)

  it "creates the record, its number and its membership, dated from the form and without a payment" do
    expect(import(ready)).to eq([ { "source_file" => "330.png", "number" => "26C330", "result" => "created", "message" => nil } ])

    person = Person.find_by!(member_number: "26C330")
    expect(person).to have_attributes(full_name: "Prenom Nom330", zip_code: "31000", town: "Toulouse")
    expect(person.member_number_histories.sole.member_number).to eq("26C330")
    expect(person.memberships.sole).to have_attributes(
      membership_type: circus, started_at: Date.new(2026, 3, 10), status: "active",
      legacy_number: "26C330", import_source: "paper_form", imported_at: Time.current
    )
    expect(Payment.count).to eq(0)
  end

  it "gives a Basic membership to a U number" do
    import(ready("26U012", payment_amount: "1", birth_date: nil))

    expect(Membership.sole).to have_attributes(membership_type: basic, legacy_number: "26U012")
  end

  it "imports only the forms that are ok or reviewed" do
    results = import(ready("330"), ready("331", status: "warn"), ready("332", status: "error", reviewed: "1"), ready("333", status: nil))

    expect(results.pluck("result")).to eq(%w[created not_ready created not_ready])
    expect(Membership.pluck(:legacy_number)).to contain_exactly("26C330", "26C332")
  end

  it "writes nothing the second time, even if the member's number was changed since" do
    create(:contribution_formula, :pack10, name: "Carnet de 10", price_cents: 3000)
    form = ready(pass_product: "Carnet de 10", tickets_used: "12/03/2026 | x")
    import(form)
    Person.sole.member_number_histories.delete_all
    Person.sole.update!(member_number: "26C900")

    expect { expect(import(form).sole["result"]).to eq("duplicate") }.not_to change { counts }
  end

  it "saves nothing in a dry run, and still sees two forms that clash" do
    forms = [ ready("330"), ready("331", email: "fiche330@example.test") ]

    expect { expect(import(*forms, dry_run: true).pluck("result")).to eq(%w[created conflict]) }.not_to change { counts }
  end

  it "adds the pass: every ticket is counted, only the dated ones become attendances" do
    pack = create(:contribution_formula, :pack10, name: "Carnet de 10", price_cents: 3000)
    import(ready(payment_amount: "40", pass_product: "carnet de 10", tickets_used: "12/03/2026 | x | 19/03/2026"))

    contribution = Contribution.sole
    expect(contribution).to have_attributes(contribution_formula: pack, sessions_remaining: 7, status: "active", expires_at: nil, legacy_number: "26C330")
    expect(contribution.purchased_at.to_date).to eq(Date.new(2026, 3, 10))
    expect(Attendance.order(:date).map { |attendance| [ attendance.date, attendance.contribution, attendance.legacy_number ] })
      .to eq([ [ Date.new(2026, 3, 12), contribution, "26C330" ], [ Date.new(2026, 3, 19), contribution, "26C330" ] ])
  end

  it "does not reopen a pass that is used up or over" do
    create(:contribution_formula, :pack10, name: "Carnet de 10")
    create(:contribution_formula, :trimester, name: "Trimestriel")
    create(:contribution_formula, :day, name: "Journée")
    import(ready("330", pass_product: "Carnet de 10", tickets_used: ([ "x" ] * 10).join(" | ")),
           ready("331", pass_product: "trimestre"), ready("332", pass_product: "journée", tickets_used: "10/03/2026"))

    expect(Contribution.order(:legacy_number).map(&:status)).to eq(%w[consumed expired consumed])
  end

  [ false, true ].each do |dry_run|
    it "leaves nothing of a refused form behind (dry run: #{dry_run})" do
      results = nil
      expect { results = import(ready(pass_product: "Stage été"), dry_run:) }.not_to change { counts }

      expect(results.sole).to include("result" => "error", "message" => I18n.t("intake.issues.unknown_pass", value: "Stage été"))
    end
  end

  it "adds this year's membership to a member of last year" do
    person = create(:person, first_name: "Prenom", last_name: "Nom330", email: "fiche330@example.test", member_number: "25C010")

    expect(import(ready).sole["result"]).to eq("renewed")
    expect(person.reload.member_number).to eq("26C330")
    expect(person.memberships.sole.legacy_number).to eq("26C330")
  end

  it "never merges on a shared contact, even reviewed" do
    create(:person, first_name: "Parent", email: "fiche330@example.test")

    expect { expect(import(ready(reviewed: "1")).sole["result"]).to eq("conflict") }.not_to change(Person, :count)
  end
end
