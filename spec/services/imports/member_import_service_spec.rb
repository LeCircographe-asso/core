# frozen_string_literal: true

require "rails_helper"

RSpec.describe Imports::MemberImportService do
  let!(:admin) { create(:user, :admin) }
  let!(:membership_type) { create(:membership_type, category: :circus, price_cents: 1000, effective_until: nil) }

  def run_import(*lines)
    run = create_import_run(import_csv(*lines), user: admin)
    described_class.new(import_run: run).call
    run.reload
  end

  it "creates the record, its number history, membership and a payment recorded by the importing admin" do
    run = run_import(import_csv_line(amount: "19,99"))

    row = run.import_rows.sole
    expect(row).to have_attributes(status: "created", line_number: 2)
    person = row.person
    expect(person.member_number_histories.sole.member_number).to eq("25C001")
    expect(person.memberships.sole.membership_type).to eq(membership_type)
    payment = person.payments.sole
    expect(payment).to have_attributes(total_cents: 1999, recorded_by_id: admin.id)
    expect(payment.created_at.to_date).to eq(Date.new(2025, 8, 10))
    expect(person.memberships.sole.created_at.to_date).to eq(Date.new(2025, 8, 10))
    expect(person.created_at.to_date).to eq(Date.new(2025, 8, 10))
    expect(run).to have_attributes(status: "completed", total_rows: 1, processed_rows: 1)
    expect(JournalEntry.find_by(event: "import.completed")).to have_attributes(actor: admin, data: include("import_run_id" => run.id, "rows" => 1))
  end

  it "streams the progress card while it runs, then reloads the report once finished" do
    run = create_import_run(import_csv(import_csv_line), user: admin)
    stream = Turbo::StreamsChannel.send(:stream_name_from, run)

    expect { described_class.new(import_run: run).call }
      .to have_broadcasted_to(stream).with(a_string_including('target="import_run_progress"', "<progress"))
      .and have_enqueued_job(Turbo::Streams::BroadcastStreamJob).at_least(:once)
  end

  it "keeps a re-import idempotent: same number is a duplicate, nothing is written" do
    run_import(import_csv_line)

    expect { run_import(import_csv_line) }.not_to change(Person, :count)
    expect(ImportRun.last.import_rows.sole).to be_duplicate
  end

  it "raises a conflict, not a silent failure, when a parent and child share an email" do
    run = run_import(import_csv_line, import_csv_line(member_number: "25C002", first_name: "Léo", phone: "0611111111"))

    conflict = run.import_rows.find_by(line_number: 3)
    expect(conflict).to be_conflict
    expect(conflict.conflicting_people.map(&:first_name)).to eq([ "Alice" ])
    expect(Person.where(first_name: "Léo")).to be_none
  end

  it "flags the same person with another member number as a conflict (second membership?)" do
    run = run_import(import_csv_line, import_csv_line(member_number: "25C270"))

    expect(run.import_rows.find_by(line_number: 3)).to have_attributes(status: "conflict", message: include("25C270"))
  end

  it "adds a renewal from a later year to the same record and moves the current number forward" do
    run_import(import_csv_line)
    run = run_import(import_csv_line(member_number: "26C014", payment_date: "15/01/2026"))

    row = run.import_rows.sole
    expect(row).to have_attributes(status: "renewed", message: include("2026"))
    person = row.person
    expect(person.reload.member_number).to eq("26C014")
    expect(person.memberships.count).to eq(2)
    expect(person.member_number_histories.order(:assigned_at).map { |h| [ h.member_number, h.replaced_at.present? ] })
      .to eq([ [ "25C001", true ], [ "26C014", false ] ])
    expect(run.years).to eq([ 2026 ])
  end

  it "starts an early renewal the day after the running membership ends, keeping the real payment date" do
    run_import(import_csv_line(payment_date: "10/08/2025"))
    run = run_import(import_csv_line(member_number: "26C014", payment_date: "01/07/2026"))

    person = run.import_rows.sole.person
    renewal = person.memberships.order(:started_at).last
    expect(renewal.started_at.to_date).to eq(Date.new(2026, 8, 11))
    expect(person.payments.order(:created_at).last.created_at.to_date).to eq(Date.new(2026, 7, 1))
  end

  it "keeps an untracked current number when an older year is imported" do
    person = create(:person, first_name: "Alice", last_name: "Dupont", email: "alice@example.test", phone: "0600000000",
                             member_number: "26C014")

    run = run_import(import_csv_line(member_number: "25C001"))

    expect(run.import_rows.sole).to be_renewed
    expect(person.reload.member_number).to eq("26C014")
    expect(person.member_number_histories.pluck(:member_number)).to contain_exactly("25C001", "26C014")
  end

  it "leaves an unreadable number on a known person for review" do
    run_import(import_csv_line)
    run = run_import(import_csv_line(member_number: "C-??"))

    expect(run.import_rows.sole).to have_attributes(status: "conflict", message: include("C-??"))
  end

  it "dates a known record from its oldest imported payment, never from a later one" do
    person = run_import(import_csv_line(member_number: "26C014", payment_date: "15/01/2026")).import_rows.sole.person
    expect(person.created_at.to_date).to eq(Date.new(2026, 1, 15))

    run_import(import_csv_line(member_number: "25C001"))
    expect(person.reload.created_at.to_date).to eq(Date.new(2025, 8, 10))

    run_import(import_csv_line(member_number: "26C014", payment_date: "15/01/2026"))
    expect(person.reload.created_at.to_date).to eq(Date.new(2025, 8, 10))
  end

  it "keeps the most recent number when an older year is imported afterwards" do
    run_import(import_csv_line(member_number: "26C014", payment_date: "15/01/2026"))
    run = run_import(import_csv_line(member_number: "25C001"))

    expect(run.import_rows.sole).to be_renewed
    expect(Person.find_by!(email: "alice@example.test").member_number).to eq("26C014")
  end

  it "turns a lookalike (same name and birth date, other contacts) into a conflict, never a second record" do
    run_import(import_csv_line)
    run = run_import(import_csv_line(member_number: "26C020", email: "alice.new@example.test", phone: "0699999999", payment_date: "15/01/2026"))

    expect(run.import_rows.sole).to have_attributes(status: "conflict", message: I18n.t("imports.rows.lookalike"))
    expect(Person.where(first_name: "Alice").count).to eq(1)
  end

  it "keeps invalid lines as errors with their original data for correction" do
    run = run_import(import_csv_line(email: "32.rue Brasseur 59000 lille"), import_csv_line(member_number: "25C003", first_name: "", email: "b@example.test", phone: "0622222222"))

    expect(run.import_rows.map(&:status)).to eq(%w[error error])
    expect(run.import_rows.first.data["email"]).to eq("32.rue Brasseur 59000 lille")
  end

  it "refuses a payment date that does not match the member number year, or a missing one" do
    run = run_import(import_csv_line(payment_date: "26/04/1988"),
                     import_csv_line(member_number: "26C002", first_name: "Léo", email: "leo@example.test", phone: "0611111111", payment_date: "05/12/2025"),
                     import_csv_line(member_number: "25C003", first_name: "Zoé", email: "zoe@example.test", phone: "0622222222", payment_date: ""),
                     import_csv_line(member_number: "25C004", first_name: "Max", email: "max@example.test", phone: "0633333333", payment_date: "15/03/2024"))

    expect(run.import_rows.find_by(line_number: 2)).to have_attributes(status: "error", message: include("26/04/1988", "du 01/12/2024 au 31/12/2025"))
    expect(run.import_rows.find_by(line_number: 3)).to be_created
    expect(run.import_rows.find_by(line_number: 4)).to have_attributes(status: "error", message: include("Date de paiement manquante"))
    expect(run.import_rows.find_by(line_number: 5)).to have_attributes(status: "error", message: include("15/03/2024"))
    expect(Membership.count).to eq(1)
  end

  it "refuses a payment method, an amount or a birth date it cannot read, instead of guessing" do
    run = run_import(import_csv_line(payment_method: "Autre"),
                     import_csv_line(member_number: "25C002", payment_method: ""),
                     import_csv_line(member_number: "25C003", amount: "?"),
                     import_csv_line(member_number: "25C004", birth_date: "01/08/2025"),
                     import_csv_line(member_number: "25C005", birth_date: "0198-10-05"),
                     import_csv_line(member_number: "25C006", birth_date: ""))

    expect(run.import_rows.map(&:status)).to eq(%w[error error error error error created])
    expect(run.import_rows.map(&:message)).to match([ include("« Autre »"), include("Mode de paiement inconnu"), include("Montant payé manquant"),
                                                      include("01/08/2025"), include("0198-10-05"), nil ])
    expect(Payment.count).to eq(1)
  end

  it "records a payment whose method the file says nobody knows" do
    row = run_import(import_csv_line(payment_method: "Inconnu")).import_rows.sole

    expect(row).to be_created
    expect(row.person.payments.sole).to have_attributes(payment_method: "unknown", status: "success")
  end

  it "still skips a known number whose payment method is unreadable: it was imported before the check" do
    run_import(import_csv_line)

    expect(run_import(import_csv_line(payment_method: "Autre")).import_rows.sole).to be_duplicate
  end

  it "records why the rate was reduced, so that the front desk does not ask again" do
    people = run_import(
      import_csv_line(reduced_rate_reason: "RSA"),
      import_csv_line(member_number: "25C002", first_name: "Léo", email: "leo@example.test", phone: "0611111111", reduced_rate_reason: "Autre"),
      import_csv_line(member_number: "25C003", first_name: "Max", email: "max@example.test", phone: "0622222222")
    ).import_rows.map(&:person)

    expect(people.map { |person| [ person.reduced_rate_eligible, person.reduced_rate_reason, person.reduced_rate_proof ] })
      .to eq([ [ true, "RSA", nil ], [ true, "Autre", "Import CSV" ], [ false, nil, nil ] ])
  end

  it "adds the reason to a member who renews, and never replaces one already recorded" do
    run_import(import_csv_line)
    person = run_import(import_csv_line(member_number: "26C014", payment_date: "15/01/2026", reduced_rate_reason: "Étudiant")).import_rows.sole.person
    expect(person.reload).to have_attributes(reduced_rate_eligible: true, reduced_rate_reason: "Étudiant")

    person.member_number_histories.where(member_number: "26C014").delete_all
    person.update!(member_number: "25C001")
    run_import(import_csv_line(member_number: "26C015", payment_date: "16/01/2026", reduced_rate_reason: "RSA"))
    expect(person.reload.reduced_rate_reason).to eq("Étudiant")
  end

  it "adds a missing reason when the same file is loaded again, and changes nothing else" do
    lines = [ import_csv_line(reduced_rate_reason: "RSA"), import_csv_line(member_number: "25C002", first_name: "Léo", email: "leo@example.test", phone: "0611111111") ]
    people = run_import(*lines).import_rows.map(&:person)
    people.first.update!(reduced_rate_eligible: false, reduced_rate_reason: nil)
    people.second.update!(reduced_rate_eligible: true, reduced_rate_reason: "Étudiant")

    rows = run_import(lines.first, import_csv_line(member_number: "25C002", first_name: "Léo", email: "leo@example.test", phone: "0611111111", reduced_rate_reason: "Mineur")).import_rows

    expect(rows.map(&:status)).to eq(%w[duplicate duplicate])
    expect(rows.first.message).to include("RSA")
    expect(people.map { |person| person.reload.reduced_rate_reason }).to eq(%w[RSA Étudiant])
    expect(people.first.memberships.count).to eq(1)
  end

  it "refuses an unknown reason instead of losing it" do
    expect(run_import(import_csv_line(reduced_rate_reason: "Chômage")).import_rows.sole).to have_attributes(status: "error", message: include("Chômage", "RSA"))
  end

  it "reads the emergency contact by its header, never another column that comes after the date" do
    contact = [ "Paul Dupont", "0655555555" ]
    person = run_import(import_csv_line(birth_date: "01/01/2015", emergency_contact: contact)).import_rows.sole.person
    expect(person).to have_attributes(emergency_contact_name: "Paul Dupont", emergency_contact_phone: "0655555555")

    sheet = import_csv(import_csv_line(member_number: "25C002", first_name: "Léo", email: "leo@example.test", phone: "0611111111",
                                       emergency_contact: [ "à rappeler", "" ])).sub("Contact d'urgence", "Remarques")
    run = create_import_run(sheet, user: admin)
    described_class.new(import_run: run).call
    expect(run.import_rows.sole.person.emergency_contact_name).to be_nil
  end

  it "links the newsletter subscription to the record and keeps an earlier unsubscription" do
    NewsletterSubscriber.create!(email: "leo@example.test", subscribed: false)
    run = run_import(import_csv_line(newsletter: "oui"),
                     import_csv_line(member_number: "25C002", first_name: "Léo", email: "leo@example.test", phone: "0611111111", newsletter: "oui"))

    alice, leo = run.import_rows.map(&:person)
    expect(alice.newsletter_subscriber).to be_subscribed
    expect(leo.newsletter_subscriber).not_to be_subscribed
  end

  it "follows the most recent newsletter answer, on paper or on the site" do
    paper = ->(year, answer) { run_import(import_csv_line(member_number: "#{year}C001", payment_date: "10/08/20#{year}", newsletter: answer)).import_rows.sole }
    subscriber = -> { NewsletterSubscriber.find_by(email: "alice@example.test") }

    paper.("24", "Oui")
    expect(subscriber.call).to have_attributes(subscribed: true, source: "import", subscribed_at: Time.zone.local(2024, 8, 10))
    expect(paper.("25", "Non")).to be_renewed
    expect(subscriber.call).to have_attributes(subscribed: false, unsubscribed_at: Time.zone.local(2025, 8, 10))
    paper.("23", "Oui") # an older file imported afterwards
    expect(subscriber.call).not_to be_subscribed

    subscriber.call.resubscribe! # on the site, after the 2026 form
    subscriber.call.update!(subscribed_at: Time.zone.local(2026, 9, 1))
    paper.("26", "Non")
    expect(subscriber.call).to be_subscribed
  end

  it "subscribes someone who says yes at a renewal, and leaves an empty answer alone" do
    run_import(import_csv_line(newsletter: "Non"))
    run_import(import_csv_line(member_number: "26C001", payment_date: "15/01/2026", newsletter: ""))
    expect(NewsletterSubscriber.count).to eq(0)

    run_import(import_csv_line(member_number: "27C001", payment_date: "15/12/2026", newsletter: "Oui"))
    expect(Person.find_by!(email: "alice@example.test").newsletter_subscriber).to be_subscribed
  end

  it "unsubscribes after a no, even when an older import dated the subscription from the import day" do
    run_import(import_csv_line(newsletter: "Oui"))
    NewsletterSubscriber.sole.update!(source: nil, subscribed_at: Time.current)

    run_import(import_csv_line(member_number: "26C001", payment_date: "15/01/2026", newsletter: "Non"))
    expect(NewsletterSubscriber.sole).not_to be_subscribed
  end

  it "has nothing to say about a line already imported, whatever its date or name became" do
    run_import(import_csv_line)
    Person.find_by!(email: "alice@example.test").update!(last_name: "Durand")

    run = run_import(import_csv_line(payment_date: "10/08/1990"), import_csv_line(first_name: ""), import_csv_line(payment_date: ""),
                     import_csv_line(first_name: "", birth_date: "", email: "", phone: ""))
    expect(run.import_rows.map(&:status)).to all(eq("duplicate"))
  end

  it "reports a number already given to someone else, instead of calling that person a duplicate" do
    leo = { last_name: "Martin", birth_date: "02/02/1992", email: "leo@example.test", phone: "0611111111" }
    run = run_import(import_csv_line, import_csv_line(first_name: "Léo", **leo), import_csv_line(first_name: "", **leo))

    expect(run.import_rows.order(:line_number).last(2)).to all(have_attributes(status: "error", message: include("25C001", "Alice Dupont")))
    expect(Person.where(first_name: "Léo")).to be_empty
  end

  it "leaves out numbers reserved in advance, not yet given" do
    blank = { first_name: "", birth_date: "", email: "", phone: "", amount: "", payment_date: "", payment_method: "", newsletter: "" }
    run = run_import(import_csv_line(**blank, last_name: "?"), import_csv_line(**blank, last_name: "", member_number: "25C002"),
                     import_csv_line(**blank, last_name: "Pupille", member_number: "25C003", amount: "10"))

    expect(run.import_rows.map(&:status)).to eq(%w[ignored ignored error])
  end

  it "marks the run failed instead of leaving it running on malformed CSV" do
    run = create_import_run(%(#{ImportCsvHelpers::IMPORT_CSV_HEADER}\n1,"unclosed), user: admin)
    allow(CSV).to receive(:parse).and_raise(CSV::MalformedCSVError.new("Unclosed quoted field", 2))

    described_class.new(import_run: run).call

    expect(run.reload).to have_attributes(status: "failed", error_message: include("Unclosed"))
  end
end
