# frozen_string_literal: true

require "rails_helper"

RSpec.describe People::Purger do
  let!(:person) { create(:person, member_number: "26C901") }
  let!(:user) { create(:user, person: person, system_role: :no_role) }
  let(:admin) { create(:user, system_role: :super_admin) }
  let!(:payment) { create(:payment, :success, :with_membership_line, person: person, recorded_by: admin, total_cents: 400) }

  let(:import_run) { ImportRun.create!(user: admin, filename: "a.csv", file: { io: StringIO.new("x"), filename: "a.csv" }) }

  def purge(*people, confirm: true)
    described_class.new(person_ids: people.map(&:id), confirm: confirm).call
  end

  before do
    PaymentAuditLog.log(payment, admin, "create")
    create(:member_number_history, person: person, member_number: "26C901")
  end

  it "deletes the record with its account, payments, membership and numbers, and leaves a trace" do
    contribution = create(:contribution, person: person)
    create(:attendance, person: person, contribution: contribution)
    create(:newsletter_subscriber, person: person, email: person.email)
    create(:session, user: user)

    result = purge(person)

    expect(result).to have_attributes(success?: true, confirmed: true)
    expect(result.people.first).to include(payment_ids: [ payment.id ], total_cents: 400, numbers: [ "26C901" ])
    [ Payment, PaymentLine, PaymentAuditLog, Membership, Contribution, Attendance, MemberNumberHistory, NewsletterSubscriber, Session ]
      .each { |model| expect(model.count).to eq(0), model.name }
    expect(Person.exists?(person.id)).to be(false)
    expect(User.exists?(user.id)).to be(false)
    entry = JournalEntry.find_by(event: "person.purged")
    expect(entry.data).to include("purged_person_id" => person.id, "total_cents" => 400)
    expect(entry.data.to_json).not_to include(person.last_name)
  end

  it "only previews without the confirmation" do
    result = purge(person, confirm: false)

    expect(result).to have_attributes(success?: true, confirmed: false)
    expect(result.people.first).to include(total_cents: 400, memberships: 1)
    expect(payment.reload.payment_lines.count).to eq(1)
    expect(person.reload.user).to eq(user)
    expect(JournalEntry.where(event: "person.purged")).to be_empty
  end

  it "deletes records linked to each other together" do
    other = create(:person)
    create(:payment, :success, person: other, recorded_by: user)

    expect(purge(person, other).success?).to be(true)
    expect(Payment.count).to eq(0)
  end

  it "keeps messages, bug reports and import lines, which no longer name the record" do
    message = ContactMessage.create!(person: person, name: "X", email: "x@example.test", category: "general", body: "Bonjour à toute l'équipe", handled_by_user: user)
    duplicate = import_run.import_rows.create!(line_number: 2, status: :duplicate, person: person, data: {})
    conflict = import_run.import_rows.create!(line_number: 3, status: :conflict, data: {}, conflicting_person_ids: [ person.id, 999 ])

    result = purge(person)

    expect(result.success?).to be(true), result.message
    expect(result.detached).to include("contact_messages.handled_by_user_id" => 1, "import_rows.person_id" => 1)
    expect(message.reload).to have_attributes(person_id: nil, handled_by_user_id: nil)
    expect(duplicate.reload.person_id).to be_nil
    expect(conflict.reload.conflicting_person_ids).to eq([ 999 ])
  end

  describe "what is refused" do
    def expect_refusal(key, *people, **details)
      result = purge(*people)

      expect(result.success?).to be(false)
      expect(result.message).to eq(I18n.t("services.person_purger.#{key}", **details))
      expect(Person.where(id: people.map(&:id)).count).to eq(people.size)
      expect(Payment.exists?(payment.id)).to be(true)
    end

    it "an unknown record, or no record at all" do
      expect(described_class.new(person_ids: [ person.id, 999_999 ], confirm: true).call.message).to include("999999")
      expect(described_class.new(person_ids: [], confirm: true).call.success?).to be(false)
      expect(Person.exists?(person.id)).to be(true)
    end

    it "an account with a staff role" do
      user.update!(system_role: :volunteer)
      expect_refusal(:staff, person)
    end

    it "a record created by a file import" do
      import_run.import_rows.create!(line_number: 2, status: :created, person: person, data: {})
      expect_refusal(:imported, person)
    end

    it "a payment made for someone else, or by someone else" do
      friend = create(:person)
      contribution = create(:contribution, person: friend)
      create(:payment_line, payment: payment, item: contribution, item_type: "Contribution", person: friend, amount_cents: 100)

      expect_refusal(:shared, person)
      expect_refusal(:shared, friend)
    end

    it "a pack lent to someone else" do
      pack = create(:contribution, person: person)
      attendance = create(:attendance, person: create(:person))
      attendance.contribution = pack
      attendance.save!(validate: false)

      expect_refusal(:shared, person)
    end

    it "an account that recorded a payment of someone else" do
      create(:payment, :success, person: create(:person), recorded_by: user)
      expect_refusal(:required, person, column: "payments.recorded_by_id", count: 1)
    end
  end
end
