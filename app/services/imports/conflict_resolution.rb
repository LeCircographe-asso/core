# frozen_string_literal: true

module Imports
  # Arbitrage d'une ligne en conflit (lot 1, S2) : créer la fiche sans le contact déjà pris, rattacher
  # l'adhésion à une fiche existante, ou ignorer. La décision et son auteur restent sur la ligne.
  class ConflictResolution
    DECISIONS = %w[create_without_contact attach ignore].freeze
    Result = Struct.new(:success?, :message, keyword_init: true)

    def initialize(row:, decision:, by:, person_id: nil)
      @row = row
      @decision = decision.to_s
      @by = by
      @person_id = person_id
    end

    def call
      return failure(I18n.t("imports.resolution.not_a_conflict")) unless row.conflict?
      return failure(I18n.t("imports.resolution.unknown_decision")) unless DECISIONS.include?(decision)

      ActiveRecord::Base.transaction do
        person = apply
        row.update!(status: status_for_decision, person: person, resolved_by_user: by, resolved_at: Time.current)
      end
      Result.new(success?: true, message: I18n.t("imports.resolution.done.#{decision}"))
    rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotFound, MemberRowImporter::Error => e
      failure(e.message)
    end

    private

    attr_reader :row, :decision, :by, :person_id

    def apply
      return if decision == "ignore"

      importer = MemberRowImporter.new(row: MemberRow.new(row.data), recorded_by: by)
      problem = importer.value_problem
      raise MemberRowImporter::Error, I18n.t("imports.resolution.correct_first", message: problem) if problem

      case decision
      when "create_without_contact" then importer.create_person!(drop_conflicting_contacts: true)
      when "attach" then importer.attach_to!(row.conflicting_people.find(person_id))
      end
    end

    def status_for_decision
      { "create_without_contact" => :created_without_contact, "attach" => :attached, "ignore" => :ignored }.fetch(decision)
    end

    def failure(message)
      Result.new(success?: false, message: message)
    end
  end
end
