# frozen_string_literal: true

module Admin
  class MembershipsController < BaseController
    # Liste globale (index) + adhésion d'un membre, ressource singulière imbriquée :
    # /admin/members/:member_id/membership (show new create update destroy).
    before_action :set_person, except: :index
    before_action :set_current_membership, only: %i[update destroy]
    before_action :set_breadcrumbs

    def index
      @people = Person.includes(:user, memberships: :membership_type).all
      add_breadcrumb I18n.t("breadcrumbs.admin.memberships.management"), nil
    end

    def show
      @membership = @person.current_membership
      @membership_types = MembershipType.all
      @contribution_formulas = ContributionFormula.all

      add_person_context_breadcrumbs(@person, I18n.t("breadcrumbs.admin.memberships.membership"))
    end

    # Both rates are always offered: the reduced rate is declared while buying, not beforehand
    # (see #update_person_for_sale!).
    def new
      @current_membership = @person.current_membership
      types = MembershipType.current_versions.order(:price_cents).group_by { |type| @person.membership_purchase_kind(type) }
      @is_upgrade = types.key?(:upgrade) && (params[:upgrade] == "true" || @person.membership_renewal_date.nil?)
      @membership_types = @is_upgrade ? types[:upgrade] : types.values_at(:new, :renewal).flatten.compact
      return redirect_already_covered if @current_membership && @membership_types.empty?

      @renewal_date = @person.membership_renewal_date unless @is_upgrade
      add_person_context_breadcrumbs(@person, new_page_title)
    end

    def create
      params_hash = membership_purchase_params
      membership_type = MembershipType.find(params_hash[:membership_type_id])
      kind = @person.membership_purchase_kind(membership_type)
      renewal_date = @person.membership_renewal_date
      return redirect_already_covered unless kind
      return unless update_person_for_sale!(membership_type, params_hash)

      result = People::MembershipSale.for(
        person: @person,
        membership_type: membership_type,
        payment_method: payment_method_from(params_hash),
        recorded_by_id: Current.user.id,
        custom_amount_cents: custom_amount_from(params_hash),
        offer_reason: params_hash[:offer_reason],
        donation_cents: donation_cents_from(params_hash)
      ).call

      if result.success?
        return redirect_already_covered if result.try(:already_existed)

        redirect_to admin_member_path(@person),
                    notice: sale_notice(kind, membership_type, result, params_hash, renewal_date) + member_number_change_suffix(result)
      else
        failure_key = kind == :upgrade ? ".upgrade_failed_alert" : ".membership_creation_failed_alert"
        redirect_to new_admin_member_membership_path(@person, upgrade: (true if kind == :upgrade)),
                    alert: t(failure_key, message: result.message)
      end
    end

    def update
      result = People::MembershipUpdater.new(
        membership_id: @membership.id,
        membership_type_id: membership_params[:membership_type_id],
        started_at: membership_params[:started_at],
        ended_at: membership_params[:ended_at],
        updated_by_id: Current.user.id
      ).call

      if result.success?
        redirect_to admin_member_path(@person), notice: t(".success")
      else
        redirect_to admin_member_path(@person), alert: result.message, status: :see_other
      end
    end

    def destroy
      result = People::MembershipDeactivator.new(
        membership_id: @membership.id,
        deactivated_by_id: Current.user.id,
        reason: "Désactivation via interface admin"
      ).call

      if result.success?
        redirect_to admin_member_path(@person), notice: t(".deactivated"), status: :see_other
      else
        redirect_to admin_member_path(@person), alert: result.message, status: :see_other
      end
    end

    private

    def set_person
      @person = Person.find(params.expect(:member_id))
    end

    def set_current_membership
      @membership = @person.current_membership
      return if @membership

      redirect_to admin_member_path(@person), alert: t("admin.memberships.no_current_membership_alert"), status: :see_other
    end

    def set_breadcrumbs
      add_breadcrumb I18n.t("breadcrumbs.admin.common.dashboard"), admin_dashboard_index_path
    end

    def membership_params
      params.expect(membership: %i[membership_type_id payment_method started_at ended_at])
    end

    def membership_purchase_params
      params.expect(membership: [ :membership_type_id, :payment_method, :custom_amount_cents, :offer_reason, :upgrade, :donation_amount,
                                  *People::MembershipRequirements::FIELDS ])
    end

    def payment_method_from(params_hash)
      params_hash[:payment_method].presence || "cash"
    end

    def custom_amount_from(params_hash)
      return nil unless params_hash[:payment_method] == "offered"

      params_hash[:custom_amount_cents].to_i
    end

    def donation_cents_from(params_hash)
      return nil if params_hash[:donation_amount].blank?

      cents = Priceable.euros_to_cents(params_hash[:donation_amount])
      cents.positive? ? cents : nil
    end

    def redirect_already_covered
      redirect_to admin_member_path(@person), alert: t("admin.memberships.create.duplicate_active"), status: :see_other
    end

    # Déclare le tarif réduit sur la personne au moment même du choix de l'adhésion,
    # plutôt que d'exiger une déclaration préalable sur la fiche. Voir Person#reduced_rate_consistency
    # pour la validation (raison obligatoire, justificatif si "Autre").
    # Les informations manquantes pour adhérer (People::MembershipRequirements) se complètent au même moment.
    def update_person_for_sale!(membership_type, params_hash)
      People::MembershipRequirements.complete(@person, params_hash)
      if membership_type.reduced_rate?
        @person.assign_attributes(
          reduced_rate_eligible: true,
          reduced_rate_reason: params[:reduced_rate_reason].presence,
          reduced_rate_proof: params[:reduced_rate_proof].presence
        )
      end

      return true if @person.save

      redirect_to new_admin_member_membership_path(@person, upgrade: params_hash[:upgrade].presence),
                  alert: @person.errors.full_messages.to_sentence
      false
    end

    def new_page_title
      return I18n.t("breadcrumbs.admin.memberships.upgrade_to_circus") if @is_upgrade
      return t("admin.memberships.new.renew") if @renewal_date

      I18n.t("breadcrumbs.admin.memberships.new_membership")
    end

    def sale_notice(kind, membership_type, result, params_hash, renewal_date)
      return t("admin.memberships.create.renewed", name: membership_type.name, date: l(renewal_date)) if kind == :renewal
      return t("admin.memberships.create.success_with_contribution_hint") if kind == :new
      return t("admin.memberships.create.upgrade_notice_offered", name: membership_type.name) if payment_method_from(params_hash) == "offered"

      amount = result.payment&.total_cents || membership_type.price_cents
      t("admin.memberships.create.upgrade_notice_paid", name: membership_type.name, amount: (amount / 100.0).round(2))
    end

    def member_number_change_suffix(result)
      return "" unless result.member_number_changed

      I18n.t(
        "admin.memberships.create.member_number_changed_suffix",
        old_number: result.old_member_number,
        new_number: result.new_member_number
      )
    end
  end
end
