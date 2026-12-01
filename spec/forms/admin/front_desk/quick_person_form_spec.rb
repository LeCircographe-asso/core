# frozen_string_literal: true

require "rails_helper"

RSpec.describe Admin::FrontDesk::QuickPersonForm do
  let(:adult) { { first_name: "Lola", last_name: "Trapeze", birth_date: Date.new(1990, 5, 1), email: "lola@example.test" } }

  it "creates the person with the minimum front desk data" do
    form = described_class.new(adult)

    expect { expect(form.save).to be(true) }.to change(Person, :count).by(1)
    expect(form.person).to have_attributes(first_name: "Lola", last_name: "Trapeze", email: "lola@example.test")
  end

  it "requires a birth date" do
    form = described_class.new(adult.except(:birth_date))

    expect(form.save).to be(false)
    expect(form.errors).to include(:birth_date)
  end

  it "requires an email or a phone" do
    form = described_class.new(adult.except(:email))

    expect(form.save).to be(false)
    expect(form.errors.full_messages).to include(I18n.t("admin.front_desk.quick_person_form.email_or_phone"))
  end

  describe "minors" do
    let(:child) { adult.merge(birth_date: 10.years.ago.to_date, email: nil, phone: "0611223344") }

    it "requires an emergency contact" do
      form = described_class.new(child)

      expect(form.save).to be(false)
      expect(form.errors.full_messages).to include(I18n.t("admin.front_desk.quick_person_form.emergency_contact_required"))
    end

    it "creates a minor with an emergency contact, on the reduced rate" do
      form = described_class.new(child.merge(emergency_contact_name: "Parent Trapeze", emergency_contact_phone: "0699887766"))

      expect(form.save).to be(true)
      expect(form.person).to have_attributes(is_minor: true, reduced_rate_eligible: true)
    end
  end

  it "refuses to reuse another person's email (a child takes no parent contact)" do
    parent = create(:person, email: "parent@example.test")
    form = described_class.new(adult.merge(email: parent.email))

    expect(form.save).to be(false)
    expect(form.errors[:base]).to be_present
  end

  describe ".prefilled" do
    it "splits the search into first and last name and copies the payer as emergency contact" do
      payer = create(:person, first_name: "Paul", last_name: "Parent", phone: "0611111111")

      form = described_class.prefilled(query: "Lola Trapeze Volante", payer: payer)

      expect(form).to have_attributes(first_name: "Lola", last_name: "Trapeze Volante",
                                       emergency_contact_name: "Paul Parent", emergency_contact_phone: "0611111111")
    end

    it "uses a single word as the last name" do
      expect(described_class.prefilled(query: "Trapeze")).to have_attributes(first_name: nil, last_name: "Trapeze")
    end
  end
end
