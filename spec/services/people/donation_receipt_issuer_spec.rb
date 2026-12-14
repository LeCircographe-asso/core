# frozen_string_literal: true

require "rails_helper"

RSpec.describe People::DonationReceiptIssuer do
  let(:payment) { create(:payment, status: :success) }
  let(:donation_line) do
    create(:payment_line, payment: payment, item_type: "Donation", item_id: payment.id, amount_cents: 500, description: "Don libre")
  end

  describe "#call" do
    it "issues a receipt with a year-prefixed sequential number and a snapshotted issuer" do
      result = described_class.new(payment_line: donation_line, issued_at: Time.zone.local(2026, 3, 1)).call

      expect(result.success?).to be(true)
      expect(result.donation_receipt.number).to eq("2026-001")
      expect(result.donation_receipt.issuer).to eq("Le Circographe")
      expect(result.donation_receipt.issued_at).to eq(Time.zone.local(2026, 3, 1))
    end

    it "increments the sequence for the same year" do
      other_payment = create(:payment, status: :success)
      other_line = create(:payment_line, payment: other_payment, item_type: "Donation", item_id: other_payment.id)
      described_class.new(payment_line: other_line, issued_at: Time.zone.local(2026, 1, 5)).call

      result = described_class.new(payment_line: donation_line, issued_at: Time.zone.local(2026, 6, 1)).call

      expect(result.donation_receipt.number).to eq("2026-002")
    end

    it "keeps counting after the second receipt of the year" do
      numbers = Array.new(4) do
        other_payment = create(:payment, status: :success)
        other_line = create(:payment_line, payment: other_payment, item_type: "Donation", item_id: other_payment.id)
        described_class.new(payment_line: other_line, issued_at: Time.zone.local(2026, 1, 5)).call.donation_receipt&.number
      end

      expect(numbers).to eq(%w[2026-001 2026-002 2026-003 2026-004])
    end

    it "keeps counting after 999" do
      numbers = %w[2026-999 2026-1000].map do |number|
        other_payment = create(:payment, status: :success)
        other_line = create(:payment_line, payment: other_payment, item_type: "Donation", item_id: other_payment.id)
        DonationReceipt.create!(payment_line: other_line, number: number, issued_at: Time.current, issuer: "x", donor_name: "x").number
      end
      expect(numbers.size).to eq(2)

      result = described_class.new(payment_line: donation_line, issued_at: Time.zone.local(2026, 6, 1)).call

      expect(result.donation_receipt.number).to eq("2026-1001")
    end

    it "restarts the sequence on a new calendar year" do
      other_payment = create(:payment, status: :success)
      other_line = create(:payment_line, payment: other_payment, item_type: "Donation", item_id: other_payment.id)
      described_class.new(payment_line: other_line, issued_at: Time.zone.local(2025, 12, 31)).call

      result = described_class.new(payment_line: donation_line, issued_at: Time.zone.local(2026, 1, 2)).call

      expect(result.donation_receipt.number).to eq("2026-001")
    end

    it "prints the registered office as the issuer's address" do
      result = described_class.new(payment_line: donation_line).call

      expect(result.donation_receipt.issuer_address).to eq(AssociationProfile.registered_office)
    end

    it "reads the issuer from ASSOCIATION_RECEIPT_ISSUER when set" do
      original = ENV["ASSOCIATION_RECEIPT_ISSUER"]
      ENV["ASSOCIATION_RECEIPT_ISSUER"] = "Le Circographe - 12 rue du Cirque, 75000 Paris"

      result = described_class.new(payment_line: donation_line).call

      expect(result.donation_receipt.issuer).to eq("Le Circographe - 12 rue du Cirque, 75000 Paris")
    ensure
      ENV["ASSOCIATION_RECEIPT_ISSUER"] = original
    end

    it "fires instrumentation" do
      issuer = described_class.new(payment_line: donation_line)

      expect { issuer.call }.to instrument("donation.receipt_issued")
    end

    it "fails when the payment_line is not a donation" do
      membership_line = create(:payment_line, payment: payment, item_type: "MembershipType")

      result = described_class.new(payment_line: membership_line).call

      expect(result.success?).to be(false)
      expect(result.message).to include(I18n.t("services.errors.not_a_donation"))
    end

    it "fails when a receipt already exists for the payment_line" do
      described_class.new(payment_line: donation_line).call

      result = described_class.new(payment_line: donation_line).call

      expect(result.success?).to be(false)
      expect(result.message).to include(I18n.t("services.errors.receipt_already_exists"))
      expect(result.donation_receipt).to be_present
    end

    it "fails when payment_line is missing" do
      result = described_class.new.call

      expect(result.success?).to be(false)
      expect(result.message).to include("Données invalides")
    end

    it "fails when payment_line_id does not resolve" do
      result = described_class.new(payment_line_id: 999_999).call

      expect(result.success?).to be(false)
      expect(result.message).to include(I18n.t("services.errors.record_not_found"))
    end

    it "snapshots the donor's name and address at issuance" do
      payment.person.update!(address: "5 rue du Trapèze", zip_code: "75011", town: "Paris", country: "France")

      result = described_class.new(payment_line: donation_line).call

      expect(result.donation_receipt.donor_name).to eq(payment.person.full_name)
      expect(result.donation_receipt.donor_address).to eq("5 rue du Trapèze\n75011 Paris\nFrance")
    end

    it "fails when the payment is not successful" do
      pending_payment = create(:payment, status: :pending)
      pending_line = create(:payment_line, payment: pending_payment, item_type: "Donation", item_id: pending_payment.id)

      result = described_class.new(payment_line: pending_line).call

      expect(result.success?).to be(false)
      expect(result.message).to include(I18n.t("services.errors.payment_not_successful"))
    end

    it "fails when the payment method is 'offered'" do
      offered_payment = create(:payment, :success, :offered)
      offered_line = create(:payment_line, payment: offered_payment, item_type: "Donation", item_id: offered_payment.id)

      result = described_class.new(payment_line: offered_line).call

      expect(result.success?).to be(false)
      expect(result.message).to include(I18n.t("services.errors.offered_donation_no_receipt"))
    end
  end
end
