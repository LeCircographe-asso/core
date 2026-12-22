# frozen_string_literal: true

require "rails_helper"

RSpec.describe Admin::JournalHelper, type: :helper do
  it "translates the field names, shows amounts in euros and booleans as yes / no" do
    entry = JournalEntry.new(event: "payment.cancelled", data: { "payment_id" => 12, "amount_cents" => 1250, "enabled" => true })

    expect(helper.journal_details(entry)).to eq("N° de paiement : 12 · Montant : 12,50 € · Activée : Oui")
  end

  it "labels an export period as a date range, not a before / after" do
    entry = JournalEntry.new(event: "export.admin", data: { "from" => "2026-01-01", "to" => "2026-06-30" })

    expect(helper.journal_details(entry)).to eq("Du : 2026-01-01 · Au : 2026-06-30")
  end

  it "names the payment method and the number of lines in plain words" do
    entry = JournalEntry.new(event: "payment.created", data: { "payment_method" => "transfer", "lines_count" => 2 })

    expect(helper.journal_details(entry)).to eq("Moyen de paiement : Virement · Nombre de lignes : 2")
  end

  it "falls back on a readable name for a field without a label" do
    entry = JournalEntry.new(event: "payment.updated", data: { "to_formula_id" => 4 })

    expect(helper.journal_details(entry)).to eq("To formula : 4")
  end
end
