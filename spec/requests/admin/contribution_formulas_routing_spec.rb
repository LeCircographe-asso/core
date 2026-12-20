# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin contribution formulas routes", type: :request do
  let(:admin) { create(:user, :admin) }

  before { login_as(admin) }

  it "sends the former lists to the Prices page" do
    [ admin_contribution_formulas_path, admin_membership_types_path ].each do |former_path|
      get former_path

      expect(response).to redirect_to(admin_hubs_memberships_path)
    end
  end

  it "does not expose legacy subscription_plans index route anymore" do
    expect { admin_subscription_plans_path }.to raise_error(NameError)
  end
end
