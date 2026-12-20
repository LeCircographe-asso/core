# frozen_string_literal: true

require "rails_helper"

RSpec.describe Exports::Memberships do
  it "writes the key of the original memberships, and the name of those an admin added" do
    arts = MembershipCategory.create!(name: "Arts graphiques", opens_training: true, rank: 5)
    [ create(:membership_type, :basic), create(:membership_type, :circus), create(:membership_type, membership_category: arts) ].each do |type|
      create(:membership, membership_type: type)
    end

    rows = CSV.parse(described_class.new.to_csv.delete_prefix(Exports::Base::BOM), headers: true)
    expect(rows.pluck("category")).to contain_exactly("basic", "circus", "Arts graphiques")
  end
end
