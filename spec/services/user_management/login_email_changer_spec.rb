# frozen_string_literal: true

require "rails_helper"

RSpec.describe UserManagement::LoginEmailChanger do
  include ActiveJob::TestHelper

  let(:admin) { create(:user, :admin) }
  let(:target) { create(:user, email_address: "old@example.com") }

  def change(user:, by:, email: "new@example.com")
    described_class.new(user_id: user.id, email_address: email, changed_by_id: by.id).call
  end

  it "changes the login email, notifies the previous address and emits an id-only audit event" do
    events = []
    subscriber = ActiveSupport::Notifications.subscribe("user.login_email_changed") { |*, payload| events << payload }

    expect { change(user: target, by: admin) }
      .to have_enqueued_mail(UserMailer, :login_email_changed)

    expect(target.reload.email_address).to eq("new@example.com")
    expect(events).to contain_exactly(user_id: target.id, person_id: target.person_id, changed_by_id: admin.id)
  ensure
    ActiveSupport::Notifications.unsubscribe(subscriber)
  end

  it "signs the account out everywhere" do
    target.sessions.create!(user_agent: "phone", ip_address: "10.0.0.2")

    change(user: target, by: admin)

    expect(target.sessions.count).to eq(0)
  end

  it "cancels a pending self-service email change" do
    target.update!(pending_email_address: "pending@example.com")

    change(user: target, by: admin)

    expect(target.reload.pending_email_address).to be_nil
  end

  it "refuses an admin on another admin or a super admin" do
    [ create(:user, :admin), create(:user, :super_admin) ].each do |peer|
      result = change(user: peer, by: admin)

      expect(result).not_to be_success
      expect(peer.reload.email_address).not_to eq("new@example.com")
    end
  end

  it "refuses one's own account (Mon espace handles it, with a code)" do
    expect(change(user: admin, by: admin)).not_to be_success
  end

  it "refuses volunteers" do
    expect(change(user: target, by: create(:user, :volunteer))).not_to be_success
  end

  it "refuses an address already used by another account" do
    create(:user, email_address: "taken@example.com")

    result = change(user: target, by: admin, email: "taken@example.com")

    expect(result).not_to be_success
    expect(target.reload.email_address).to eq("old@example.com")
  end

  it "does nothing when the address does not change" do
    expect { change(user: target, by: admin, email: " OLD@example.com ") }
      .not_to have_enqueued_mail(UserMailer, :login_email_changed)
  end
end
