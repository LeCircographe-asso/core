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

  it "needs neither an email nor a phone" do
    expect(described_class.new(adult.except(:email)).save).to be(true)
  end

  it "refuses someone who already has a record: same name, whatever the accents, and same birth date" do
    create(:person, first_name: "LOLA", last_name: "Trapèze", birth_date: adult[:birth_date])
    form = described_class.new(adult)

    expect { form.save }.not_to change(Person, :count)
    expect(form.errors.full_messages).to include(I18n.t("admin.new_person_rules.already_known", name: "Lola Trapeze"))
  end

  it "accepts a namesake born on another day" do
    create(:person, first_name: "Lola", last_name: "Trapeze", birth_date: Date.new(1991, 5, 1))

    expect(described_class.new(adult).save).to be(true)
  end

  it "refuses a birth date in the future" do
    expect(described_class.new(adult.merge(birth_date: Date.tomorrow)).save).to be(false)
  end

  describe "minors" do
    let(:child) { adult.merge(birth_date: 10.years.ago.to_date, email: nil, phone: "0611223344") }

    it "does not need the emergency contact yet: it is asked when a Circus membership is sold" do
      expect(described_class.new(child).save).to be(true)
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
