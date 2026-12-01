# frozen_string_literal: true

module Roleable
  extend ActiveSupport::Concern

  # [filename sous app/assets/images, alt text] — source unique, utilisée par
  # MembershipCardHelper et Admin::Members::MemberHeaderComponent.
  AVATARS = {
    "super_admin" => [ "super_admin.webp", "Avatar Super administrateur" ],
    "admin" => [ "admin.webp", "Avatar Administrateur" ],
    "volunteer" => [ "volunteer.webp", "Avatar Bénévole" ],
    "no_role" => [ "users.png", "Avatar" ]
  }.freeze
  DEFAULT_AVATAR = [ "users.png", "Avatar" ].freeze

  # Libellé du rôle — source unique : config/locales (admin.roles.labels).
  def role_humanized
    I18n.t("admin.roles.labels.#{system_role}", default: system_role.to_s.humanize)
  end

  # Le rôle est une fonction staff : `no_role` = compte web sans rôle, sans accès à l'administration
  # (ex-`web_visitor`, valeur entière 3 inchangée — cf. docs/migrations/vocabulary_migration.md).
  def has_system_role?
    system_role.present? && !no_role?
  end

  def avatar_filename
    avatar_source_and_alt.first
  end

  def avatar_alt
    avatar_source_and_alt.last
  end

  # Les prédicats de rôle exact (super_admin?, admin?, volunteer?, no_role?)
  # sont générés nativement par `enum :system_role` sur User — ne pas les
  # redéfinir ici (ça créerait un conflit silencieux, cf. docs/domain/role_permissions.md).

  # Vérifie une permission du catalogue (Permissions) : seule façon de tester un droit.
  def can?(permission)
    Permissions.granted?(system_role, permission)
  end

  private

  def avatar_source_and_alt
    AVATARS.fetch(system_role, DEFAULT_AVATAR)
  end
end
