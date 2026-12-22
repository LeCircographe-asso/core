# frozen_string_literal: true

# Catalogue des permissions : source unique de « qui peut faire quoi » (cf. docs/domain/role_permissions.md).
# Une permission est un verbe métier « ressource.action ». Un rôle est un paquet de permissions.
# - Ajouter une permission : la déclarer dans le bon paquet, puis la vérifier avec User#can? /
#   Admin::BaseController.require_permission.
# - Ajouter un rôle : une entrée dans ROLES (et la valeur dans l'enum User#system_role).
module Permissions
  FRONT_DESK = %w[
    admin_zone.access
    members.create members.edit_profile accounts.invite
    sales.record memberships.offer attendances.manage events.manage notepad.write exceptional_closures.manage
  ].freeze

  ADMIN = (FRONT_DESK + %w[
    members.archive accounts.manage roles.assign contact_messages.manage room_bookings.manage
    attendance_lists.delete payments.correct memberships.correct items.offer member_numbers.edit pricing.manage
    site_pages.manage blog.manage gallery.manage board_members.manage partners.manage milestones.manage
    opening_hours.manage exceptional_closures.notify
    exports.run imports.run duplicates.merge bug_reports.review donation_receipts.issue journal.read
  ]).freeze

  SUPER_ADMIN = (ADMIN + %w[members.restore feature_flags.manage data_health.review audience.read sumup_trial.run]).freeze

  ALL = SUPER_ADMIN.to_set.freeze

  ROLES = {
    "super_admin" => SUPER_ADMIN,
    "admin" => ADMIN,
    "volunteer" => FRONT_DESK,
    "no_role" => []
  }.transform_values { |permissions| permissions.to_set.freeze }.freeze

  # Une permission inconnue lève une erreur : une faute de frappe ne doit jamais refuser (ou accorder) en silence.
  def self.granted?(role, permission)
    raise ArgumentError, "Unknown permission: #{permission}" unless ALL.include?(permission)

    ROLES.fetch(role.to_s, Set.new).include?(permission)
  end

  def self.roles_granted(permission)
    ROLES.keys.select { |role| granted?(role, permission) }
  end
end
