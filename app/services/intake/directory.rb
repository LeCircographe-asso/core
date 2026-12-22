# frozen_string_literal: true

module Intake
  # Finds who has the same name, email or phone among many, without comparing each one with all the others.
  class Directory
    # `rows`: { entry => its Imports::MemberRow }, the entry being what the searches return.
    def initialize(rows)
      @by_name = rows.keys.group_by { |entry| name(rows[entry]) }
      @by_contact = Hash.new { |hash, contact| hash[contact] = [] }
      rows.each { |entry, row| contacts(row).each { |contact| @by_contact[contact] << entry } }
    end

    def same_name(row) = name(row).present? ? @by_name.fetch(name(row), []) : []

    def same_contact(row) = contacts(row).flat_map { |contact| @by_contact.fetch(contact, []) }.uniq

    private

    def name(row) = Person.identity_key(row.first_name, row.last_name)

    def contacts(row) = [ row.email, row.phone.to_s.delete("^0-9") ].compact_blank
  end
end
