# frozen_string_literal: true

require "rails_helper"

RSpec.describe People::PaymentCoverage do
  let(:volunteer) { create(:user, :volunteer) }
  let(:admin) { create(:user, :admin) }
  let(:person) { create(:person) }
  let(:circus) { create(:membership_type, :circus, price_cents: 1000) }
  let(:pack10) { create(:contribution_formula, :pack10, price_cents: 7000) }
  let(:payment) { buy }

  def buy
    FrontDesk::Checkout.new(recorded_by: volunteer, payer_id: person.id, payment_method: "cash",
                            items: [ { person_id: person.id, membership_type_id: circus.id, contribution_formula_id: pack10.id } ]).call.payment
  end

  def cancel
    People::PaymentCanceller.new(payment_id: payment.id, deleted_by_id: admin.id, reason: "Erreur").call
  end

  def restore
    People::PaymentRestorer.new(payment_id: payment.id, restored_by_id: admin.id, reason: "Erreur").call
  end

  it "stops the membership and the contribution of a cancelled payment, and logs who did it" do
    expect(cancel.success?).to be(true)

    expect(person.memberships.sole).to be_inactive
    expect(person.contributions.sole).to be_inactive
    expect(payment.payment_audit_logs.where(action: %w[status_change coverage_stopped]).pluck(:user_id).uniq).to eq([ admin.id ])
  end

  it "gives them back when the payment is restored" do
    cancel

    expect(restore.success?).to be(true)
    expect(person.memberships.sole).to be_active
    expect(person.contributions.sole).to be_active
  end

  it "keeps the sessions already used" do
    payment
    person.contributions.sole.update!(sessions_remaining: 4)
    cancel
    restore

    expect(person.contributions.sole).to have_attributes(status: "active", sessions_remaining: 4)
  end

  it "does not bring back what was already stopped before the cancellation" do
    payment
    person.contributions.sole.update!(status: :suspended)
    cancel
    restore

    expect(person.contributions.sole).to be_suspended
  end

  it "refuses to restore when something else was bought since, and changes nothing" do
    cancel
    buy

    result = restore

    expect(result.success?).to be(false)
    expect(payment.reload).to be_cancelled
    expect(person.memberships.active.count).to eq(1)
    expect(person.contributions.active.count).to eq(1)
  end

  it "refuses to change the status of a payment cancelled by someone else in the meantime" do
    cancel
    result = People::PaymentUpdater.new(payment_id: payment.id, status: "success", payment_method: "card", updated_by_id: admin.id).call

    expect(result.success?).to be(false)
    expect(payment.reload).to have_attributes(status: "cancel", payment_method: "cash")
  end

  it "cancels once, even with a stale copy of the payment" do
    stale = Payment.find(payment.id)
    cancel
    result = People::PaymentCanceller.new(payment: stale, deleted_by_id: admin.id, reason: "Erreur").call

    expect(result.success?).to be(false)
    expect(payment.payment_audit_logs.where(action: "status_change").count).to eq(1)
  end

  it "logs a change of payment method" do
    People::PaymentUpdater.new(payment_id: payment.id, payment_method: "card", updated_by_id: admin.id).call

    log = payment.payment_audit_logs.find_by(action: "update")
    expect(log.user_id).to eq(admin.id)
    expect(JSON.parse(log.change_data)).to eq("payment_method" => %w[cash card])
  end
end
