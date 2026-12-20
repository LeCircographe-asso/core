# frozen_string_literal: true

module Admin
  class HubsController < BaseController
    require_permission "site_pages.manage", only: :pages

    # La page « Tarifs » : adhésions (une carte chacune, ses prix dedans), cotisations et tarifs.
    # Visible de toute l'équipe ; seul `pricing.manage` voit les boutons.
    def memberships
      @can_manage = current_user.can?("pricing.manage")
      types = MembershipType.current_versions.includes(:membership_category, :rate).to_a
      @prices = types.sort_by { |type| [ type.rate.rank, type.rate_id, type.price_cents ] }.group_by(&:membership_category_id)
      @categories = MembershipCategory.ordered.select { |category| @prices.key?(category.id) || category.key.nil? }
      @membership_counts = Membership.where(membership_type: types).group(:membership_type_id).count
      @formulas = ContributionFormula.current_versions.by_terms
      @contribution_counts = Contribution.where(contribution_formula: @formulas).group(:contribution_formula_id).count
      @group_offers = GroupOffer.current_versions.ordered.includes(:membership_category)
      @group_counts = Payment.where(group_offer_id: @group_offers).where.not(status: :cancel).group(:group_offer_id).count
      @rates = Rate.ordered
      @archived_types = MembershipType.where.not(effective_until: nil).order(effective_until: :desc)
      @archived_formulas = ContributionFormula.where.not(effective_until: nil).order(effective_until: :desc)
      @archived_group_offers = GroupOffer.where.not(effective_until: nil).order(effective_until: :desc)
      add_breadcrumb t(".title"), nil
    end

    def pages
      add_breadcrumb t(".title"), nil
    end
  end
end
