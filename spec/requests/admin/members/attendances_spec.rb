# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin::Members::Attendances", type: :request do
  let(:pack10) { create(:contribution_formula, :pack10) }

  before { login_as(create(:user, :volunteer)) }

  def check_in(person)
    post admin_member_attendances_path(person)
    expect(response).to redirect_to(admin_member_path(person))
  end

  it "uses the person's own contribution" do
    person = create(:person, :with_circus_membership)
    contribution = create(:contribution, person: person, contribution_formula: pack10, sessions_remaining: 5)

    expect { check_in(person) }.to change(person.attendances.at_training, :count).by(1)

    expect(contribution.reload.sessions_remaining).to eq(4)
    expect(flash[:notice]).to include(person.full_name)
  end

  it "lets a Basic visitor in, without a contribution" do
    person = create(:person, :with_basic_membership)

    expect { check_in(person) }.to change(person.attendances, :count).by(1)
    expect(person.attendances.sole.contribution).to be_nil
  end

  it "records one attendance and uses one session, even when sent twice" do
    person = create(:person, :with_circus_membership)
    contribution = create(:contribution, person: person, contribution_formula: pack10, sessions_remaining: 5)

    expect { 2.times { check_in(person) } }.to change(person.attendances, :count).by(1)

    expect(contribution.reload.sessions_remaining).to eq(4)
    expect(flash[:alert]).to eq(I18n.t("services.front_desk_checkout.already_present", name: person.full_name))
  end

  it "records nothing without a contribution or a membership, and says why" do
    [ create(:person, :with_circus_membership), create(:person) ].each do |person|
      expect { check_in(person) }.not_to change(Attendance, :count)
      expect(flash[:alert]).to include(person.full_name)
    end
  end

  it "sends the former window to the front desk" do
    get "/admin/members/12/attendances/new"
    expect(response).to redirect_to(admin_front_desk_path(person_id: 12))
  end
end
