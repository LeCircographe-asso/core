# frozen_string_literal: true

module Admin
  module Members
    class IndexQuery
      def initialize(params)
        @params = params
      end

      def call
        apply_sort(apply_search(apply_filter(base_query)))
      end

      private

      attr_reader :params

      def base_query
        (archived? ? Person.archived : Person.active).includes(
          :user,
          :member_number_histories,
          memberships: { membership_type: :membership_category },
          contributions: :contribution_formula
        )
      end

      # The only filter that leaves the active records.
      def archived? = params[:filter] == "archived"

      def apply_filter(relation)
        case params[:filter]
        when "with_active_membership"
          relation.with_active_membership
        when "without_active_membership"
          relation.without_active_membership
        when "with_expiring_membership"
          relation.with_expiring_membership
        when "with_expired_membership"
          relation.with_expired_membership
        when "without_membership"
          relation.without_membership
        when "with_user_account"
          relation.with_user_account
        when "without_user_account"
          relation.without_user_account
        when /\Acategory_(\d+)\z/
          relation.where(id: Membership.ongoing.in_category(Regexp.last_match(1)).select(:person_id))
        else
          relation
        end
      end

      def apply_search(relation)
        return relation if params[:search].blank?

        relation.search_by_contact(params[:search])
      end

      def apply_sort(relation)
        relation.order(:last_name, :first_name)
      end
    end
  end
end
