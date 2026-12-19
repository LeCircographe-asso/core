# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Admin::SumupTrials", type: :request do
  let(:page) { Nokogiri::HTML5(response.body) }
  let(:affiliate_key) { "key-test" }

  before { allow(Sumup).to receive(:affiliate_key).and_return(affiliate_key) }

  def link_params
    uri = URI.parse(page.at_css("#sumup_pay")["href"])
    expect("#{uri.scheme}://#{uri.host}#{uri.path}").to eq("sumupmerchant://pay/1.0")
    URI.decode_www_form(uri.query).to_h
  end

  it "is for super admins only" do
    get admin_sumup_trial_path
    expect(response).to have_http_status(:redirect)

    %i[volunteer admin].each do |role|
      login_as(create(:user, role))

      get admin_sumup_trial_path
      expect(response).to redirect_to(admin_dashboard_index_path)

      get admin_dashboard_index_path
      expect(response.body).not_to include(admin_sumup_trial_path)
    end
  end

  context "when signed in as a super admin" do
    before { login_as(create(:user, :super_admin)) }

    it "opens SumUp with 1 € and comes back to this page" do
      get admin_sumup_trial_path

      expect(link_params).to include(
        "total" => "1.00", "amount" => "1.00", "currency" => "EUR", "affiliate-key" => "key-test", "app-id" => Sumup::APP_ID,
        "callback" => admin_sumup_trial_url, "foreign-tx-id" => a_string_starting_with("essai-")
      )
      expect(page.at_css("#sumup_pay")["href"]).not_to include("+")
    end

    it "uses a new reference each time, and shows the one it sent" do
      references = Array.new(2) do
        get admin_sumup_trial_path
        Nokogiri::HTML5(response.body).at_css("#sumup_pay")["href"][/essai-[\h-]+/]
      end
      expect(references.uniq.size).to eq(2)

      get admin_sumup_trial_path, params: { "smp-status" => "success", "smp-tx-code" => "TEENSK4W2K" }

      expect(page.at_css("#sumup_answer").text).to include(references.last, "TEENSK4W2K", I18n.t("admin.sumup_trials.show.missing"))
    end

    it "records no payment when SumUp answers that it is paid" do
      expect { get admin_sumup_trial_path, params: { "smp-status" => "success" } }.not_to change(Payment, :count)

      expect(page.at_css("[role=status]").text).to include(I18n.t("admin.sumup_trials.show.outcomes.success"))
    end

    it "says why a payment failed" do
      get admin_sumup_trial_path, params: { "smp-status" => "failed", "smp-failure-cause" => "geolocation-required" }

      expect(page.at_css("[role=status]").text).to include(
        I18n.t("admin.sumup_trials.show.outcomes.failed"), I18n.t("admin.sumup_trials.show.failure_causes.geolocation-required")
      )
    end

    it "shows an unexpected answer as text, never as a success" do
      get admin_sumup_trial_path, params: { "smp-status" => "paid", "smp-failure-cause" => "other", "smp-message" => "<script>x</script>" }

      expect(page.at_css("[role=status]").text).to include(I18n.t("admin.sumup_trials.show.outcomes.unknown"))
      expect(page.at_css("#sumup_answer script")).to be_nil
      expect(page.at_css("#sumup_answer").text).to include("<script>x</script>")
    end

    context "without an affiliate key" do
      let(:affiliate_key) { nil }

      it "explains what is missing instead of offering the button" do
        get admin_sumup_trial_path

        expect(page.at_css("#sumup_pay")).to be_nil
        expect(page.at_css("[role=status]").text).to include(Sumup::APP_ID)
      end
    end
  end
end
