# frozen_string_literal: true

module Admin
  module Members
    # « Marquer présent » de la fiche : même règle que l'accueil (FrontDesk::TrainingVisit), en un appui.
    # Vendre une cotisation ou utiliser un carnet prêté se fait à l'accueil.
    class AttendancesController < BaseController
      require_permission "attendances.manage"

      def create
        person = Person.active.find(params.expect(:member_id))
        visit = ::FrontDesk::TrainingVisit.new
        return back_to(person, alert: t("services.front_desk_checkout.already_present", name: person.full_name)) if visit.present?(person)

        attendance, reason = visit.check_in(person)
        back_to(person, **(attendance ? { notice: t(".recorded", name: person.full_name) } : { alert: reason }))
      end

      private

      def back_to(person, **)
        redirect_to(admin_member_path(person), status: :see_other, **)
      end
    end
  end
end
