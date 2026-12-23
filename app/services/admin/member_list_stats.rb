# frozen_string_literal: true

module Admin
  # Chiffres de la page Membres : ce sont ses filtres rapides. Tous suivent la recherche en cours
  # (base_people), jamais le filtre choisi, pour qu'ils ne bougent pas quand on clique.
  class MemberListStats
    def initialize(base_people: nil)
      @base_people = base_people || Person.active
    end

    def call
      # Same count as Membership.ongoing_counts, kept to the people listed (the search in progress).
      memberships = Membership.where(person_id: base_people.unscope(:order).select(:id)).ongoing_counts
      {
        total_people: base_people.count,
        people_without_user: base_people.where.missing(:user).count,
        active_members: base_people.with_active_membership.count,
        expiring_members: base_people.with_expiring_membership.count,
        expired_members: base_people.with_expired_membership.count,
        new_users_yesterday: User.where(created_at: 1.day.ago.all_day).count,
        memberships_by_category: memberships[:by_category],
        active_memberships: memberships[:active]
      }
    end

    private

    attr_reader :base_people
  end
end
