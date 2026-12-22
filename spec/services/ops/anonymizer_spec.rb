# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ops::Anonymizer do
  subject(:anonymizer) { described_class.new(ActiveRecord::Base.connection) }

  describe "the classification of the schema" do
    # table => its text and JSON columns, read from db/schema.rb.
    let(:schema) do
      table = nil
      Rails.root.join("db/schema.rb").each_line.with_object(Hash.new { |hash, key| hash[key] = [] }) do |line, columns|
        if (match = line.match(/create_table "(\w+)"/)) then table = match[1]
        elsif line.start_with?("  end") then table = nil
        elsif table && (match = line.match(/t\.(?:string|text|json|binary) "(\w+)"/)) then columns[table] << match[1]
        end
      end
    end

    it "says what happens to every text column: a new one must be classified before it ships" do
      unclassified = schema.flat_map do |table, columns|
        rule = described_class::RULES[table]
        next [ "#{table} (whole table)" ] if rule.nil?
        next [] unless rule.is_a?(Hash)

        (columns - rule.fetch(:scrub).keys - rule.fetch(:keep, [])).map { |column| "#{table}.#{column}" }
      end

      expect(unclassified).to be_empty, "Classify in Ops::Anonymizer::RULES: #{unclassified.join(', ')}"
    end
  end

  describe "#call" do
    let(:person) do
      create(:person, first_name: "Marguerite", last_name: "Vraienom", email: "marguerite@realmail.org", phone: "0611223344",
                      address: "12 rue Vraie", notes: "Note privée", birth_date: Date.new(1990, 6, 17), town: "Toulouse")
    end
    let!(:user) { create(:user, person: person) }
    let!(:payment) { create(:payment, person: person, notes: "Chèque de sa mère") }
    let!(:subscriber) { create(:newsletter_subscriber, person: person, email: "marguerite@realmail.org") }
    let!(:orphan) { create(:newsletter_subscriber, email: "inconnue@realmail.org") }

    before do
      user.sessions.create!(ip_address: "203.0.113.7", user_agent: "Firefox")
      JournalEntry.record_event("person.archived", person_id: person.id, reason: "Marguerite a demandé")
      anonymizer.call
    end

    it "replaces the identity and keeps what is not personal" do
      expect(person.reload).to have_attributes(email: "membre#{person.id}@example.test", address: "1 rue de l'Exemple", notes: nil,
                                               birth_date: Date.new(1990, 6, 1), town: "Toulouse")
      expect([ person.first_name, person.last_name, person.phone ]).not_to include("Marguerite", "Vraienom", "0611223344")
      expect(payment.reload).to have_attributes(notes: nil, total_cents: payment.total_cents, person_id: person.id)
    end

    it "gives every account the same development password and the record's address" do
      expect(user.reload.email_address).to eq(person.reload.email)
      expect(user.authenticate(described_class::DEV_PASSWORD)).to be_truthy
    end

    it "keeps the newsletter tied to the person, with new links" do
      expect(subscriber.reload.email).to eq("membre#{person.id}@example.test")
      expect(orphan.reload.email).to eq("abonne#{orphan.id}@example.test")
      expect(subscriber.unsubscribe_token).not_to eq(orphan.unsubscribe_token)
    end

    it "deletes sessions and the journal, and reports nothing left" do
      expect(Session.count).to eq(0)
      expect(JournalEntry.count).to eq(0)
      expect(anonymizer.leaks).to be_empty
    end

    it "gives the same fake identity at every run" do
      first = person.reload.attributes.slice("first_name", "last_name", "email", "phone")
      anonymizer.call

      expect(person.reload.attributes.slice("first_name", "last_name", "email", "phone")).to eq(first)
    end
  end

  it "reports a real address that is still there" do
    create(:person, email: "encore@realmail.org")

    expect(anonymizer.leaks).to include("people.email: 1 real address(es)")
  end

  describe ".refusal" do
    let(:copy) { Rails.root.join("tmp/anonymizer_spec_copy.sqlite3").tap { |file| FileUtils.touch(file) } }

    after { FileUtils.rm_f(copy) }

    def refusal(path, **options) = described_class.refusal(path, **{ env: "development", confirm: "anonymize" }.merge(options))

    it "accepts a copy outside the app's storage, in development, once confirmed" do
      expect(refusal(copy)).to be_nil
    end

    it "refuses everywhere else" do
      expect(refusal(copy, env: "staging")).to include("only in development")
      expect(refusal(copy, env: "production")).to include("only in development")
      expect(refusal(copy, confirm: nil)).to include("CONFIRM=anonymize")
      expect(refusal(nil)).to include("ANONYMIZE_DATABASE")
      expect(refusal(Rails.root.join("tmp/missing.sqlite3"))).to include("does not exist")
    end

    it "refuses the app's own databases" do
      Dir.mktmpdir do |dir|
        live = Pathname(dir).join("production.sqlite3").tap { |file| FileUtils.touch(file) }
        expect(refusal(live)).to include("live database")
      end
      expect(refusal(Rails.root.join("storage/development.sqlite3"))).to include("app's storage").or include("does not exist")
    end
  end
end
