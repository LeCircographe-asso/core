# frozen_string_literal: true

require "rails_helper"

RSpec.describe Admin::Payments::PaymentSummaryComponent, type: :component do
  it "shows the received total once, with donations as a part of it (not added on top)" do
    render_inline(described_class.new(total_amount: 10_000, total_donation: 3_000))

    expect(page).to have_text("100,00 €")
    expect(page).to have_text("30,00 €")
    expect(page).to have_no_text("130,00 €")
    expect(page).to have_no_text("Revenus totaux")
  end

  it "mentions the offered amount only when there is one" do
    render_inline(described_class.new(total_amount: 10_000, total_offered: 1_500))

    expect(page).to have_text("15,00 €")
  end
  it "shows each status as a filter of the list with its count, the one in use marked" do
    render_inline(described_class.new(status_counts: { "success" => 4, "cancel" => 1 }, filter_params: { "status" => "cancel", "search" => "abc", "page" => "3" }))

    expect(page.all("nav a").map { |link| link.text.squish }).to eq([ "Tous 5", "Réussis 4", "En attente 0", "Annulés 1" ])
    expect(page.find("nav a[aria-current]").text.squish).to eq("Annulés 1")
    href = page.find_link("Réussis 4")[:href]
    expect(href).to include("status=success", "search=abc")
    expect(href).not_to include("page=")
    expect(page.find_link("Tous 5")[:href]).not_to include("status=")
  end
end
