# frozen_string_literal: true

require "rails_helper"

RSpec.describe Intake::Checker do
  include ActiveSupport::Testing::TimeHelpers

  let(:dir) { Pathname(Dir.mktmpdir) }
  let(:members) { Intake::MembersFile.new(dir.join("adherents.csv")) }

  before do
    travel_to Time.zone.local(2026, 12, 20, 12)
    create(:membership_type, :circus, price_cents: 1000)
  end

  after { dir.rmtree }

  def check(*forms)
    described_class.new(forms, members:).call
  end

  def issue(key, **) = I18n.t("intake.issues.#{key}", **)

  it "accepts a form that agrees with everything" do
    form = intake_form
    result = check(form)

    expect(form.data).to include("status" => "ok", "issues" => nil)
    expect(result.counts).to eq("ok" => 1)
  end

  it "lists the expected numbers that are neither on a form nor in the spreadsheet" do
    dir.join("adherents.csv").write(import_csv(import_csv_line(member_number: "26C326"), "328,26C328,,,,,,,,,,,,,,,,,,"))
    missing = check(intake_form("325"), intake_form("327")).missing_numbers

    expect(missing).to start_with("26C328", "26C329").and end_with("26C522")
    expect(missing.size).to eq(195)
  end

  it "refuses a number read on two forms, on both" do
    forms = [ intake_form("330", source_file: "a.png"), intake_form("26C330", source_file: "b.png", last_name: "Autre", email: "b@example.test", phone: nil) ]
    check(*forms)

    expect(forms.pluck("status")).to eq(%w[error error])
    expect(forms.first["issues"]).to include(issue(:number_taken_twice, files: "b.png"))
  end

  it "uses the numbers in the name of the PDF to spot a misread one and suggest the right one" do
    place = ->(page) { "scan 325 à 374.pdf p.#{page}" }
    right, misread, twice, unreadable = forms = [ intake_form("325", source_file: place["001"]), intake_form("426", source_file: place["002"]),
                                                  intake_form("325", source_file: place["003"]), intake_form("3Z8", source_file: place["004"]) ]
    check(*forms)

    expect(right["issues"]).not_to include("place")
    expect(misread["issues"]).to include(issue(:number_not_in_file, first: 325, last: 374), issue(:number_by_place, number: "26C326"))
    expect(twice["issues"]).to include(issue(:number_by_place, number: "26C327"))
    expect(unreadable["issues"]).to include(issue(:number_by_place, number: "26C328"))
  end

  it "does not expect anything from a file without numbers in its name" do
    form = intake_form("330", source_file: "fiches.pdf p.002")
    check(form)

    expect(form["status"]).to eq("ok")
  end

  it "forgets a page that was set aside, such as the same form scanned twice" do
    kept, copy = intake_form("330"), intake_form("330", source_file: "copy.png", reviewed: "non")
    check(kept, copy)

    expect(kept["status"]).to eq("ok")
    expect(copy.state).to eq("aside")
  end

  it "warns about a number out of the expected ones" do
    out = intake_form("600")
    check(out)

    expect(out.data).to include("status" => "warn", "issues" => issue(:number_out_of_range, first: 325, last: 522))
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

  it "does not blame a form for a neighbor dated from another year" do
    form, misread = intake_form("330"), intake_form("331", form_date: "17/08/2012")
    check(form, misread)

    expect(form["status"]).to eq("ok")
    expect(misread["issues"]).to eq(issue(:date_out_of_season, suggestion: "10/03/2026"))
  end

  it "warns about an answer that the import would take for a no" do
    form = intake_form(newsletter: "peut-être", image_rights: "non", get_involved: "oui")
    check(form)

    expect(form.data).to include("status" => "warn", "issues" => issue(:answer_unclear, field: "Newsletter", value: "peut-être"))
  end

  it "asks a person to read a sheet written entirely by hand" do
    form = intake_form(handwritten: "oui")
    check(form)

    expect(form.data).to include("status" => "warn", "issues" => issue(:handwritten))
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

  it "warns about a circus member without a date of birth" do
    form = intake_form("330", birth_date: nil)
    check(form)

    expect(form.data).to include("status" => "warn", "issues" => issue(:birth_date_missing))
  end

  it "leaves Basic memberships out: the members' import would make them Circus ones" do
    form = intake_form("26U010", payment_amount: "1")
    check(form)

    expect(form["status"]).to eq("error")
    expect(form["issues"]).to include(issue(:basic_membership))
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

  it "asks for what the members' import refuses to guess: the amount and how it was paid" do
    total = intake_form("330", payment_amount: "40")
    unpaid = intake_form("331", payment_amount: nil, payment_method: nil)
    offered = intake_form("332", payment_amount: nil, payment_method: "offert")
    check(total, unpaid, offered)

    expect(total.data).to include("status" => "warn", "issues" => issue(:amount_unexpected, amount: "40", prices: "10 €"))
    expect(unpaid.data).to include("status" => "error", "issues" => "#{issue(:payment_method_unclear, value: '∅')} ; #{issue(:amount_missing, value: '∅')}")
    expect(offered["status"]).to eq("ok")
  end

  it "compares with the members' spreadsheet" do
    dir.join("adherents.csv").write(import_csv(
      import_csv_line(member_number: "26C330", first_name: "PRENOM", last_name: "nom330"),
      import_csv_line(member_number: "26C331", first_name: "Quelqu'un", last_name: "Dautre"),
      import_csv_line(member_number: "26C100", first_name: "Prenom", last_name: "Nom332"),
      import_csv_line(member_number: "25C100", first_name: "Prenom", last_name: "Nom333"),
      import_csv_line(member_number: "26C101", first_name: "Parent", last_name: "Test", email: "fiche334@example.test")
    ))
    known, taken, twice, renewal, child = forms = %w[330 331 332 333 334].map { |number| intake_form(number) }
    check(*forms)

    expect(known.data).to include("status" => "known", "issues" => issue(:already_in_file))
    expect(taken.data).to include("status" => "error", "issues" => issue(:number_of_someone_else, name: "Quelqu'un Dautre (26C331)"))
    expect(twice.data).to include("status" => "warn", "issues" => issue(:already_member, numbers: "26C100"))
    expect(renewal["status"]).to eq("ok")
    expect(child.data).to include("status" => "warn", "issues" => issue(:contact_in_file, names: "Parent Test (26C101)"))
  end

  it "spots a postal code of another department than the one of the town" do
    dir.join("adherents.csv").write(import_csv(*Array.new(3) { |index| import_csv_line(member_number: "26C00#{index}", last_name: "Autre#{index}", email: "", phone: "") }))
    wrong, right, unknown = intake_form("330", postal_code: "39200"), intake_form("331", postal_code: "31400"), intake_form("332", postal_code: "39200", city: "Ailleurs")
    check(wrong, right, unknown)

    expect(wrong["issues"]).to eq(issue(:postal_code_unusual, city: "Toulouse", usual: "31000"))
    expect([ right, unknown ].pluck("status")).to eq(%w[ok ok])
  end

  it "points at a member already known" do
    form = intake_form
    people = instance_double(Intake::KnownPeople, corrections: { "last_name" => "Durand" })
    described_class.new([ form ], members:, people:).call

    expect(form.data).to include("status" => "warn", "issues" => issue(:known_person, details: "Nom : Durand"))
  end

  it "warns about the fields that the two models read differently" do
    form = intake_form(uncertain_fields: "email | city", email: nil)
    check(form)

    expect(form.data).to include("status" => "warn", "issues" => issue(:uncertain, fields: "E-mail, Ville"))
  end
end
