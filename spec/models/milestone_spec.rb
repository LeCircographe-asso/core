# frozen_string_literal: true

require "rails_helper"

RSpec.describe Milestone, type: :model do
  include ActiveSupport::Testing::TimeHelpers

  it "needs a title and a year" do
    milestone = described_class.new

    expect(milestone).not_to be_valid
    expect(milestone.errors.attribute_names).to contain_exactly(:title, :year)
  end

  it "accepts one milestone per year, without a photo" do
    create(:milestone, year: 2024)

    expect(build(:milestone, year: 2025)).to be_valid
    expect(build(:milestone, year: 2024)).not_to be_valid
  end

  it "refuses a mistyped year" do
    expect(build(:milestone, year: 20_255)).not_to be_valid
    expect(build(:milestone, year: 25)).not_to be_valid
  end

  it "refuses a photo that is not an image" do
    milestone = build(:milestone)
    milestone.photo.attach(io: StringIO.new("notes"), filename: "notes.txt", content_type: "text/plain")

    expect(milestone).not_to be_valid
    expect(milestone.errors[:photo]).to be_present
  end

  it "follows the calendar: a coming year becomes the present one on January 1st" do
    milestone = build(:milestone, year: 2027)

    travel_to(Date.new(2026, 12, 31)) { expect(milestone.status).to eq(:future) }
    travel_to(Date.new(2027, 1, 1)) { expect(milestone.status).to eq(:present) }
    travel_to(Date.new(2028, 1, 1)) { expect(milestone.status).to eq(:past) }
  end

  describe "#remove_photo" do
    let(:milestone) { create(:milestone, :with_photo) }

    it "takes the photo off" do
      milestone.update!(remove_photo: "1")

      expect(described_class.find(milestone.id).photo).not_to be_attached
    end

    it "keeps the photo when unchecked" do
      milestone.update!(remove_photo: "0", title: "Autre titre")

      expect(described_class.find(milestone.id).photo).to be_attached
    end

    it "gives way to a new photo sent at the same time" do
      new_photo = { io: Rails.root.join("app/assets/images/small/hero_02.webp").open, filename: "hero_02.webp", content_type: "image/webp" }

      milestone.update!(remove_photo: "1", photo: new_photo)

      expect(described_class.find(milestone.id).photo.filename.to_s).to eq("hero_02.webp")
    end
  end
end
