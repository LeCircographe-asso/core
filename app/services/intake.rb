# frozen_string_literal: true

# One-off import of scanned paper membership forms, read by an AI that runs on this computer
# (docs/operations/paper_forms_import.md). Nothing here sends a form anywhere else.
# On paper, a "pass" is a Contribution and a ticked "ticket" is an Attendance.
module Intake
  SOURCE = "paper_form"
  # Circus numbers written on the forms without their prefix: "325" is 26C325.
  EXPECTED_NUMBERS = (325..522)

  def self.year = Integer(ENV.fetch("INTAKE_YEAR", 2026))

  def self.data_dir = Pathname(File.expand_path(ENV.fetch("INTAKE_DIR", "~/intake-data")))
end
