# frozen_string_literal: true

# Invented forms only: never a real one.
module IntakeHelpers
  def intake_form(number = "330", **fields)
    Intake::Form.new({
      "source_file" => "#{number}.png", "membership_number" => number, "last_name" => "Nom#{number}", "first_name" => "Prenom",
      "birth_date" => "01/01/1990", "email" => "fiche#{number}@example.test", "phone" => "0600000#{number.last(3)}",
      "address" => "1 rue Test", "postal_code" => "31000", "city" => "Toulouse", "membership_type" => "Cirque",
      "form_date" => "10/03/2026", "payment_amount" => "10", "payment_method" => "Espèces"
    }.merge(fields.stringify_keys))
  end
end

RSpec.configure { |config| config.include IntakeHelpers }
