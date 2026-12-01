# frozen_string_literal: true

require "ostruct"

module Admin
  class DashboardStatisticsService
    def initialize(base_people: nil)
      @base_people = base_people || PersonQuery.active.main_people
    end

    def call
      {
        total_people: total_people,
        people_with_user: people_with_user,
        people_without_user: people_without_user,
        new_users_yesterday: new_users_yesterday,
        basic_memberships: basic_memberships,
        circus_memberships: circus_memberships,
        active_memberships: active_memberships,
        users_this_month: users_this_month
      }
    end

    private

    attr_reader :base_people

    def total_people
      base_people.count
    end

    def people_with_user
      base_people.joins(:user).count
    end

    def people_without_user
      base_people.where.missing(:user).count
    end

    def new_users_yesterday
      User.where(created_at: 1.day.ago.all_day).count
    end

    # Adhésions en cours (statut ET dates) : une seule par personne, donc aussi le nombre d'adhérents.
    def basic_memberships
      Membership.ongoing.joins(:membership_type).where(membership_types: { category: "basic" }).count
    end

    def circus_memberships
      Membership.ongoing.joins(:membership_type).where(membership_types: { category: "circus" }).count
    end

    def active_memberships
      Membership.ongoing.count
    end

    def users_this_month
      User.this_month.count
    end
  end
end
