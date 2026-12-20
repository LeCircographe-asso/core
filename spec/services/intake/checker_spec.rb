# frozen_string_literal: true

require "rails_helper"

RSpec.describe Intake::Checker do
  include ActiveSupport::Testing::TimeHelpers

  before do
    travel_to Time.zone.local(2026, 12, 20, 12)
    create(:membership_type, :circus, price_cents: 1000)
    create(:membership_type, :basic, price_cents: 100)
  end

  def check(*forms)
    described_class.new(forms).call
  end

  def issue(key, **) = I18n.t("intake.issues.#{key}", **)

  it "accepts a form that agrees with everything" do
    form = intake_form
    result = check(form)

    expect(form.data).to include("status" => "ok", "issues" => nil)
    expect(result.counts).to eq("ok" => 1)
  end

  it "lists the numbers without a form, for both kinds of membership" do
    missing = check(intake_form("325"), intake_form("327"), intake_form("26U010", payment_amount: "1", membership_type: "Basique"),
                    intake_form("26U012", payment_amount: "1", membership_type: "Basique")).missing_numbers

    expect(missing).to include("26C326", "26C522", "26U011")
    expect(missing).not_to include("26C325", "26C327", "26U010", "26C523")
  end

  it "refuses a number read on two forms, on both" do
    forms = [ intake_form("330", source_file: "a.png"), intake_form("26C330", source_file: "b.png", last_name: "Autre", email: "b@example.test", phone: nil) ]
    check(*forms)

    expect(forms.pluck("status")).to eq(%w[error error])
    expect(forms.first["issues"]).to include(issue(:number_taken_twice, files: "b.png"))
  end

  it "warns about a number out of the expected ones, or of the other kind of membership" do
    out = intake_form("600")
    other_kind = intake_form("331", membership_type: "Adhésion basique")
    check(out, other_kind)

    expect(out.data).to include("status" => "warn", "issues" => issue(:number_out_of_range, first: 325, last: 522))
    expect(other_kind["issues"]).to eq(issue(:type_mismatch, type: "Adhésion basique"))
  end

  it "spots a date far from its neighbors without blaming them, and suggests theirs when it is missing" do
    forms = %w[330 331 332 333 334 335 336].map { |number| intake_form(number) }
    forms[3]["form_date"] = "10/08/2026"
    forms[5]["form_date"] = nil
    check(*forms)

    expect(forms.pluck("status")).to eq(%w[ok ok ok warn ok error ok])
    expect(forms[3]["issues"]).to include("10/03/2026")
    expect(forms[5]["issues"]).to include("10/03/2026")
  end

  it "follows the dates through the season" do
    forms = { "330" => "10/01/2026", "331" => "12/01/2026", "332" => "20/06/2026", "333" => "01/09/2026", "334" => "03/09/2026" }
            .map { |number, date| intake_form(number, form_date: date) }
    check(*forms)

    expect(forms.pluck("status")).to all(eq("ok"))
  end

  it "refuses a date in the future or outside the year of the number" do
    late = intake_form("330", form_date: "28/12/2026")
    old = intake_form("331", form_date: "10/03/2025")
    check(late, old)

    expect(late["issues"]).to include(issue(:date_in_future))
    expect(old["status"]).to eq("error")
  end

  it "checks the formats, including what a spreadsheet does to a phone number" do
    broken = intake_form("330", email: "pas un email", phone: "six cents", birth_date: "31/02/1990")
    cut = intake_form("331", phone: "612345678", postal_code: "1000")
    nameless = intake_form("332", first_name: nil)
    check(broken, cut, nameless)

    expect(broken["status"]).to eq("error")
    expect(broken["issues"]).to include(issue(:email_invalid, value: "pas un email"), issue(:phone_invalid, value: "six cents"),
                                        issue(:birth_date_invalid, value: "31/02/1990"))
    expect(cut.data).to include("status" => "warn")
    expect(cut["issues"]).to include("612345678", "1000")
    expect(nameless["issues"]).to eq(issue(:name_missing))
  end

  it "asks for the date of birth of circus members only" do
    circus = intake_form("330", birth_date: nil)
    basic = intake_form("26U010", birth_date: nil, membership_type: "Basique", payment_amount: "1")
    check(circus, basic)

    expect(circus.data).to include("status" => "warn", "issues" => issue(:birth_date_missing))
    expect(basic["status"]).to eq("ok")
  end

  it "warns about the same person, or the same contact, on two forms" do
    alice, again = intake_form("330", first_name: "Élise", last_name: "Test"), intake_form("331", first_name: "elise", last_name: "TEST")
    parent, child = intake_form("340", phone: "06 11 11 11 11"), intake_form("341", phone: "0611111111")
    check(alice, again, parent, child)

    expect(alice["issues"]).to eq(issue(:same_person, files: "331.png"))
    expect(again["status"]).to eq("warn")
    expect(child["issues"]).to eq(issue(:shared_contact, files: "340.png"))
    expect(parent["status"]).to eq("warn")
  end

  it "compares the amount with the prices, with or without the pass" do
    create(:contribution_formula, :pack10, name: "Carnet de 10", price_cents: 3000)
    with_pass = intake_form("330", payment_amount: "40", pass_product: "carnet 10", tickets_used: "x | x")
    membership_only = intake_form("331", pass_product: "Carnet de 10")
    wrong = intake_form("332", payment_amount: "17")
    none = intake_form("333", payment_amount: nil)
    check(with_pass, membership_only, wrong, none)

    expect([ with_pass, membership_only ].pluck("status")).to eq(%w[ok ok])
    expect(wrong["issues"]).to eq(issue(:amount_unexpected, amount: "17", price: "10 €"))
    expect(none["issues"]).to eq(issue(:amount_missing))
  end

  it "refuses a pass it cannot find, sell or count" do
    create(:contribution_formula, :pack10, name: "Carnet de 10", price_cents: 3000)
    unknown = intake_form("330", pass_product: "Stage été")
    basic = intake_form("26U010", membership_type: "Basique", payment_amount: "1", pass_product: "carnet")
    too_many = intake_form("331", pass_product: "carnet", tickets_used: ([ "x" ] * 11).join("|"))
    check(unknown, basic, too_many)

    expect(unknown["issues"]).to include(issue(:unknown_pass, value: "Stage été"))
    expect(basic["issues"]).to include(issue(:pass_needs_circus))
    expect(too_many["issues"]).to include(issue(:too_many_tickets, used: 11, count: 10))
  end

  it "reports who is already in the database" do
    create(:person, first_name: "Prenom", last_name: "Nom330", member_number: "26C330")
    create(:person, first_name: "Quelqu'un", last_name: "Dautre", birth_date: "1970-05-05", member_number: "26C331")
    create(:person, first_name: "Parent", last_name: "Nom332", email: "fiche332@example.test")
    known, taken, shared = intake_form("330"), intake_form("331"), intake_form("332")
    check(known, taken, shared)

    expect(known["status"]).to eq("warn")
    expect(taken.data).to include("status" => "error", "issues" => include("Quelqu'un Dautre"))
    expect(shared.data).to include("status" => "error", "issues" => I18n.t("imports.rows.shared_contact"))
  end

  it "warns about what the model was not sure to read" do
    form = intake_form(uncertain_fields: "email | phone")
    check(form)

    expect(form.data).to include("status" => "warn", "issues" => issue(:uncertain, fields: "email, phone"))
  end
end
