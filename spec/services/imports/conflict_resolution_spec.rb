# frozen_string_literal: true

require "rails_helper"

RSpec.describe Imports::ConflictResolution do
  let!(:admin) { create(:user, :admin) }
  let!(:membership_type) { create(:membership_type, category: :circus, price_cents: 1000, effective_until: nil) }
  let(:run) do
    create_import_run(import_csv(import_csv_line, import_csv_line(member_number: "25C002", first_name: "Léo", phone: "0611111111")),
                      user: admin).tap { |import_run| Imports::MemberImportService.new(import_run: import_run).call }
  end
  let!(:conflict) { run.import_rows.find_by!(line_number: 3) }

  it "creates the child without the parent's email and records who decided" do
    result = described_class.new(row: conflict, decision: "create_without_contact", by: admin).call

    expect(result).to be_success
    child = conflict.reload.person
    expect(child).to have_attributes(first_name: "Léo", email: nil, phone: "0611111111", member_number: "25C002")
    expect(conflict).to have_attributes(status: "created_without_contact", resolved_by_user: admin)
  end

  it "attaches the membership to the chosen existing record" do
    parent = conflict.conflicting_people.first
    parent.memberships.update_all(status: :expired, ended_at: 1.day.ago) # rubocop:disable Rails/SkipsModelValidations

    result = described_class.new(row: conflict, decision: "attach", person_id: parent.id, by: admin).call

    expect(result).to be_success
    expect(conflict.reload).to have_attributes(status: "attached", person: parent)
  end

  it "asks to correct an unreadable value first, even on a conflict left by an older import" do
    conflict.update!(data: conflict.data.merge("payment_method" => "Autre"))

    result = described_class.new(row: conflict, decision: "create_without_contact", by: admin).call

    expect(result).not_to be_success
    expect(result.message).to include("Corrigez d'abord la ligne", "« Autre »")
    expect(conflict.reload).to be_conflict
  end

  it "ignores the line without writing anything" do
    expect { described_class.new(row: conflict, decision: "ignore", by: admin).call }.not_to change(Person, :count)

    expect(conflict.reload).to be_ignored
  end

  it "refuses a row that is not a conflict" do
    created = run.import_rows.find_by!(line_number: 2)

    expect(described_class.new(row: created, decision: "ignore", by: admin).call).not_to be_success
  end
end
