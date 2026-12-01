# frozen_string_literal: true

module Admin
  class BaseController < ApplicationController
    # On évite le before_action global `require_authentication` ici : il ne distingue pas
    # « pas connecté » et « connecté sans rôle staff », ce qui renvoie parfois vers /session/new
    # alors qu’une session cookie existe déjà (compte public). On centralise la logique admin.
    skip_before_action :require_authentication
    before_action :require_admin_zone_access

    # Garde par permission du catalogue (Permissions), ex. `require_permission "blog.manage", except: %i[index show]`.
    # Un bloc par appel : plusieurs require_permission se cumulent (un second `before_action` sur le même
    # nom de méthode remplacerait le premier). Une permission inconnue échoue au chargement de la classe.
    def self.require_permission(permission, **)
      raise ArgumentError, "Unknown permission: #{permission}" unless Permissions::ALL.include?(permission)

      before_action(**) { require_permission!(permission) }
    end

    private

    def require_permission!(permission)
      return if Current.user&.can?(permission)

      redirect_to admin_dashboard_index_path, alert: I18n.t("admin.base.unauthorized_alert"), status: :see_other
    end

    def admin_person_path(person)
      admin_member_path(person)
    end

    def add_person_context_breadcrumbs(person, current_label = nil)
      add_breadcrumb I18n.t("breadcrumbs.admin.members.members_list"), admin_members_path
      add_breadcrumb person.full_name, admin_person_path(person)
      add_breadcrumb current_label, nil if current_label.present?
    end

    def require_admin_zone_access
      resume_session

      return request_authentication(alert: I18n.t("admin.base.sign_in_required_alert")) unless Current.session

      return if Current.user&.can_access_admin_zone?

      redirect_to root_path, alert: I18n.t("admin.base.staff_only_alert")
    end

    # Guard additionnel pour les actions réservées à super_admin (ex: restore,
    # destroy/edit de barème). À déclarer via `before_action :require_super_admin,
    # only: [...]` dans le contrôleur — factorisé ici pour éviter la duplication.
    def require_super_admin
      return if Current.user&.super_admin?

      redirect_to admin_dashboard_index_path, alert: I18n.t("admin.base.unauthorized_alert")
    end

    # Guard pour les actions réservées à admin/super_admin (exclut volunteer),
    # ex: exports de données personnelles. Voir docs/domain/role_permissions.md.
    # 303 : après un PATCH/DELETE refusé, le navigateur suit la redirection en GET.
    def require_admin_rights
      return if Current.user&.can_administer?

      redirect_to admin_dashboard_index_path, alert: I18n.t("admin.base.unauthorized_alert"), status: :see_other
    end
  end
end
