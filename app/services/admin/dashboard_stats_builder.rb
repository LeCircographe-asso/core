# frozen_string_literal: true

module Admin
  module DashboardStatsBuilder
    def self.call
      counts = Membership.ongoing_counts
      {
        memberships_active:      counts[:active],
        memberships_by_category: counts[:by_category],
        memberships_expiring_30: Membership.ongoing.where(ended_at: ..Membership::EXPIRING_WINDOW.from_now.to_date).count,
        memberships_expired:     Person.with_expired_membership.count,
        contributions_active:    Contribution.currently_active.count,
        persons:                 Person.count,
        users:                   User.count,
        revenue_month_cents:     Payment.received.this_month.sum(:total_cents),
        new_members_today:       Person.where(created_at: Date.current.all_day).count
      }
    end
  end
end
