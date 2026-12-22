# frozen_string_literal: true

module Admin
  module DashboardStatsBuilder
    # People are counted without the archived records, like the member list the tiles open.
    def self.call
      counts = Membership.ongoing_counts
      {
        memberships_active:      counts[:active],
        memberships_by_category: counts[:by_category],
        memberships_expiring_30: Person.active.with_expiring_membership.count,
        memberships_expired:     Person.active.with_expired_membership.count,
        contributions_active:    Contribution.currently_active.count,
        persons:                 Person.active.count,
        users:                   User.count,
        revenue_month_cents:     Payment.received.this_month.sum(:total_cents),
        new_members_today:       Person.active.where(created_at: Date.current.all_day).count
      }
    end
  end
end
