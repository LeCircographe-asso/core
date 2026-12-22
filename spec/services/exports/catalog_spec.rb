# frozen_string_literal: true

require "rails_helper"

RSpec.describe Exports::Catalog do
  def rows(export)
    CSV.parse(export.to_csv.delete_prefix(Exports::Base::BOM), headers: true)
  end

  # Header contract: changing these lists is a breaking change for downstream
  # consumers. Append only; anything else must bump `export_version`.
  describe "header contract" do
    {
      Exports::Payments => [ 1, %w[
        payment_uuid paid_at payment_status payment_method total_euros donation_euros details
        payer_person_id payer_member_number payer_last_name payer_first_name
        recorded_by_user_id offer_reason anonymized
      ] ],
      Exports::PaymentLines => [ 1, %w[
        payment_line_id payment_uuid paid_at payment_status payment_method payment_total_euros
        line_type line_label line_amount_euros
        beneficiary_person_id beneficiary_member_number beneficiary_last_name beneficiary_first_name
        payer_person_id payer_member_number payer_last_name payer_first_name
        recorded_by_user_id offer_reason anonymized
      ] ],
      Exports::Memberships => [ 1, %w[
        membership_id person_id member_number last_name first_name
        membership_type category status started_at ended_at first_joined_at created_at
      ] ],
      Exports::Contributions => [ 1, %w[
        contribution_id person_id member_number last_name first_name
        formula duration status purchased_at expires_at sessions_remaining suspended_at suspended_reason
      ] ],
      Exports::Attendances => [ 1, %w[
        attendance_id date person_id member_number last_name first_name
        attendance_list_id list_name list_type contribution_id formula
      ] ],
      Exports::Donations => [ 1, %w[
        payment_line_id payment_uuid donated_at payment_status payment_method amount_euros description
        donor_person_id donor_member_number donor_last_name donor_first_name
        receipt_number receipt_issued_at anonymized
      ] ],
      # Headers of the members spreadsheet: the import reads by position (Imports::MemberRow::COLUMNS).
      Exports::MemberSheet => [ 1, [
        "N°", "N° adhérent", "Nom", "Prénom", "Naissance", "Adresse", "CP", "Ville", "Téléphone", "Email",
        "Profession", "Spécialité", "Droit image", "Newsletter", "Implication", "Montant", "Méthode", "Date paiement",
        "Contact d'urgence", "Téléphone d'urgence", "Motif tarif réduit"
      ] ]
    }.each do |export, (version, headers)|
      it "locks #{export.key} v#{version} headers" do
        expect(export.version).to eq(version)
        expect(export.headers).to eq(headers)
      end
    end

    it "registers every export" do
      expect(described_class::ALL.map(&:key)).to eq(%w[payments payment_lines memberships contributions attendances donations member_sheet])
    end
  end

  describe ".fetch" do
    it "raises not found for an unknown key" do
      expect { described_class.fetch("people; DROP") }.to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  describe Exports::PaymentLines do
    let(:payer) { create(:person, first_name: "Paula", last_name: "Payer") }
    let(:beneficiary) { create(:person, first_name: "Bea", last_name: "Neficiary") }
    let(:payment) { create(:payment, :success, person: payer, total_cents: 4250) }

    it "exports one row per line with payer and beneficiary" do
      create(:payment_line, payment:, person: beneficiary, amount_cents: 4250)

      row = rows(described_class.new).first

      expect(row["payment_uuid"]).to eq(payment.uuid)
      expect(row["payment_total_euros"]).to eq("42.50")
      expect(row["beneficiary_last_name"]).to eq("Neficiary")
      expect(row["payer_last_name"]).to eq("Payer")
      expect(row["anonymized"]).to eq("false")
    end

    it "exports legacy MembershipUpgrade lines, which have no model class" do
      create(:payment_line, payment:, item: nil, item_type: "MembershipUpgrade", item_id: 0, description: "Upgrade")

      expect(rows(described_class.new).first["line_type"]).to eq("MembershipUpgrade")
    end

    it "batch-loads line items instead of one query per line" do
      create_list(:payment_line, 3, payment: create(:payment, :success)) # MembershipType items
      queries = []
      counter = ->(*, payload) { queries << payload[:sql] if payload[:sql].include?(%("membership_types")) }

      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { described_class.new.to_csv }

      expect(queries.size).to eq(1)
    end

    it "falls back to the payer when the line has no beneficiary" do
      create(:payment_line, payment:, person: nil)

      expect(rows(described_class.new).first["beneficiary_person_id"]).to eq(payer.id.to_s)
    end
  end

  describe Exports::Payments do
    let(:payer) { create(:person, first_name: "Paula", last_name: "Payer") }

    def donation(payment, cents)
      create(:payment_line, payment:, item: nil, item_type: "Donation", item_id: payment.id, amount_cents: cents, description: "Don")
    end

    it "exports one row per payment with its donation share and every line in the details" do
      payment = create(:payment, :success, person: payer, total_cents: 3500, created_at: Time.zone.local(2026, 3, 2, 10))
      create(:payment_line, payment:, amount_cents: 2500, description: "Adhésion")
      donation(payment, 1000)

      row = rows(described_class.new).sole

      expect(row.to_h).to include("payment_uuid" => payment.uuid, "total_euros" => "35.00", "donation_euros" => "10.00",
                                  "payer_last_name" => "Payer", "anonymized" => "false")
      expect(row["details"].split(" | ").size).to eq(2)
    end

    it "applies the payments list filters and the period" do
      kept = create(:payment, :success, :card, person: payer, total_cents: 1000, created_at: Time.zone.local(2026, 3, 2, 10))
      donation(kept, 400)
      create(:payment_line, payment: kept, amount_cents: 600, description: "Cotisation")
      create(:payment, :success, :card, person: payer, total_cents: 1000, created_at: Time.zone.local(2026, 3, 3, 10))
      create(:payment, :success, person: payer, total_cents: 900, created_at: Time.zone.local(2026, 3, 2, 11))
      create(:payment, :success, :card, person: payer, total_cents: 700, created_at: Time.zone.local(2026, 4, 1, 10))

      export = described_class.new(from: "2026-03-01", to: "2026-03-31",
                                   filters: { "payment_method" => "card", "donations_only" => "true", "unknown" => "x" })
      exported = rows(export)

      expect(exported.pluck("payment_uuid")).to eq([ kept.uuid ])
      expect(exported.first["details"].split(" | ").size).to eq(2) # « dons uniquement » garde tout le détail
      expect(export.filters).to eq(payment_method: "card", donations_only: "true")
    end
  end

  describe Exports::Donations do
    it "exports donation lines only, with the receipt number" do
      payment = create(:payment, :success, total_cents: 5000)
      donation = create(:payment_line, payment:, item: nil, item_type: "Donation", item_id: payment.id, amount_cents: 5000, description: "Don")
      create(:payment_line, payment:, amount_cents: 1000)
      DonationReceipt.create!(payment_line: donation, number: "2026-001", issued_at: Time.current, issuer: "Le Circographe", donor_name: "Donor")

      exported = rows(described_class.new)

      expect(exported.size).to eq(1)
      expect(exported.first["amount_euros"]).to eq("50.00")
      expect(exported.first["receipt_number"]).to eq("2026-001")
    end
  end

  describe "period filter" do
    it "keeps both bounds inclusive on date columns" do
      inside = [ create(:attendance, date: Date.new(2026, 1, 1)), create(:attendance, date: Date.new(2026, 1, 31)) ]
      create(:attendance, date: Date.new(2026, 2, 1))

      export = Exports::Attendances.new(from: "2026-01-01", to: "2026-01-31")

      expect(rows(export).map { |row| row["attendance_id"].to_i }).to match_array(inside.map(&:id))
      expect(export.row_count).to eq(2)
      expect(export.filename).to eq("attendances_v1_2026-01-01_2026-01-31_#{Date.current.iso8601}.csv")
    end

    it "covers whole days on datetime columns and accepts open bounds" do
      kept = create(:contribution, purchased_at: Time.zone.local(2026, 3, 15, 23, 30))
      create(:contribution, purchased_at: Time.zone.local(2026, 3, 14, 23, 59))

      ids = rows(Exports::Contributions.new(from: "2026-03-15")).map { |row| row["contribution_id"].to_i }

      expect(ids).to eq([ kept.id ])
    end

    it "ignores malformed dates" do
      create(:attendance)

      export = Exports::Attendances.new(from: "not-a-date")

      expect(export.from).to be_nil
      expect(rows(export).size).to eq(1)
    end
  end

  describe "spreadsheet safety" do
    it "neutralizes formula-like values and prefixes a BOM" do
      create(:attendance, person: create(:person, last_name: "=HYPERLINK(\"http://evil\")"))

      csv = Exports::Attendances.new.to_csv

      expect(csv).to start_with(Exports::Base::BOM)
      expect(rows(Exports::Attendances.new).first["last_name"]).to eq("'=HYPERLINK(\"http://evil\")")
    end
  end
end
