# frozen_string_literal: true

# Invented records for the mailer previews: built in memory, never saved.
module SampleRecords
  private

  def sample_person
    Person.new(id: 0, first_name: "Léa", last_name: "Exemple", email: "lea@example.com", member_number: "26C042")
  end

  def sample_user(person: sample_person)
    User.new(id: 0, person: person, email_address: "lea@example.com", password: "mot-de-passe-exemple")
  end

  def sample_membership(person: sample_person)
    Membership.new(id: 0, person: person, membership_type: MembershipType.new(name: "Cirque", membership_category: MembershipCategory.new(MembershipCategory::DEFAULTS["circus"])),
                   status: :active, started_at: 11.months.ago.to_date, ended_at: 30.days.from_now.to_date)
  end

  def sample_room_booking
    RoomBooking.new(id: 0, project_name: "Cie du Vent", contact_name: "Ada Exemple", contact_email: "ada@example.com",
                    starts_on: 20.days.from_now.to_date, ends_on: 22.days.from_now.to_date,
                    daily_start_time: "10:00", daily_end_time: "18:00",
                    participants_count: 6, technical_needs: "Trapèze fixe\nTapis de réception")
  end

  def sample_contact_message(**attributes)
    ContactMessage.new(id: 0, name: "Ada Exemple", email: "ada@example.com", category: "partnership", created_at: Time.current,
                       body: "Bonjour,\n\nNotre école aimerait organiser un atelier avec vous.\n\nMerci !", **attributes)
  end

  def sample_donation_receipt
    payment = Payment.new(id: 0, person: sample_person, payment_method: :cash, created_at: Time.current)
    line = PaymentLine.new(payment: payment, item_type: "Donation", amount_cents: 2000)
    DonationReceipt.new(id: 0, payment_line: line, number: "2026-001", issued_at: Time.current,
                        issuer: AssociationProfile.name, donor_name: "Léa Exemple")
  end
end
