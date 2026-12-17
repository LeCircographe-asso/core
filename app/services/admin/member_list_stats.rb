# frozen_string_literal: true

module Admin
  # Chiffres de la page Membres. Les totaux de personnes suivent la recherche et les filtres
  # (base_people) ; les adhésions en cours sont celles de toute l'association, comme sur l'accueil
  # du tableau de bord (Admin::DashboardStatsBuilder, même calcul : Membership.ongoing_counts).
  class MemberListStats
    def initialize(base_people: nil)
      @base_people = base_people || Person.active
    end

    def call
      memberships = Membership.ongoing_counts
      {
        total_people: base_people.count,
        people_without_user: base_people.where.missing(:user).count,
        new_users_yesterday: User.where(created_at: 1.day.ago.all_day).count,
        basic_memberships: memberships[:basic],
        circus_memberships: memberships[:circus],
        active_memberships: memberships[:active]
      }
    end

    private

    attr_reader :base_people
  end
end
