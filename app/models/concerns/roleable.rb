# frozen_string_literal: true

module Roleable
  extend ActiveSupport::Concern

  # [filename sous app/assets/images, alt text] — source unique, utilisée par
  # MembershipCardHelper et Admin::Members::MemberHeaderComponent.
  AVATARS = {
    "super_admin" => [ "super_admin.webp", "Avatar Super administrateur" ],
    "admin" => [ "admin.webp", "Avatar Administrateur" ],
    "volunteer" => [ "volunteer.webp", "Avatar Bénévole" ],
    "web_visitor" => [ "users.png", "Avatar" ]
  }.freeze
  DEFAULT_AVATAR = [ "users.png", "Avatar" ].freeze

  # Libellé du rôle — source unique : config/locales (admin.roles.labels).
  def role_humanized
    I18n.t("admin.roles.labels.#{system_role}", default: system_role.to_s.humanize)
  end

  # Le rôle est une fonction staff. `web_visitor` signifie « aucun rôle »
  # (code actuel : web_visitor, renommage prévu — cf. docs/migrations/vocabulary_migration.md).
  def has_system_role?
    system_role.present? && !web_visitor?
  end

  def avatar_filename
    avatar_source_and_alt.first
  end

  def avatar_alt
    avatar_source_and_alt.last
  end

  # Les prédicats de rôle exact (super_admin?, admin?, volunteer?, web_visitor?)
  # sont générés nativement par `enum :system_role` sur User — ne pas les
  # redéfinir ici (ça créerait un conflit silencieux, cf. docs/domain/role_permissions.md).

  # Droits d'administration élargis (super_admin OU admin). Pour l'accès brut
  # à la zone /admin (qui inclut aussi volunteer), voir User#can_access_admin_zone?.
  def can_administer?
    super_admin? || admin?
  end

  # Vérifie une permission du catalogue (Permissions). Préférer cette méthode pour tout nouveau code.
  def can?(permission)
    Permissions.granted?(system_role, permission)
  end

  # Raccourcis historiques, conservés le temps de migrer leurs appelants vers can?.
  def can_manage_users? = can?("accounts.manage")
  def can_manage_payments? = can?("sales.record")
  def can_offer_items? = can?("items.offer")
  def can_edit_member_numbers? = can?("member_numbers.edit")
  def can_manage_attendance_lists? = can?("attendances.manage")
  def can_manage_events? = can?("events.manage")
  def can_manage_blogs? = can?("blog.manage")
  def can_manage_gallery? = can?("gallery.manage")
  def can_manage_board_members? = can?("board_members.manage")
  def can_manage_partners? = can?("partners.manage")
  def can_manage_opening_hours? = can?("opening_hours.manage")
  def can_manage_notepad? = can?("notepad.write")

  private

  def avatar_source_and_alt
    AVATARS.fetch(system_role, DEFAULT_AVATAR)
  end
end
