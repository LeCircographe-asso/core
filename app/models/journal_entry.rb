# frozen_string_literal: true

# Journal des actions sensibles. Une ligne par événement instrumenté par les services
# (ActiveSupport::Notifications), écrite par config/initializers/journal.rb.
#
# audience : "admin" = travail courant (paiements, adhésions, présences, numéros, exports) ;
# "super_admin" = actions sur les comptes, import, fonctionnalités. Les bénévoles ne le voient pas.
class JournalEntry < ApplicationRecord
  RETENTION = 2.years

  EVENTS = {
    "payment.created" => "admin",
    "payment.updated" => "admin",
    "payment.cancelled" => "admin",
    "payment.restored" => "admin",
    "membership.upgraded" => "admin",
    "membership.corrected" => "admin",
    "membership.stopped" => "admin",
    "contribution.upgraded" => "admin",
    "attendance.deleted" => "admin",
    "attendance_list.created" => "admin",
    "attendance_list.updated" => "admin",
    "attendance_list.deleted" => "admin",
    "member_number.changed" => "admin",
    "donation.receipt_issued" => "admin",
    "export.admin" => "admin",
    "import.row_corrected" => "admin",
    "newsletter.updated" => "admin",
    "site_setting.updated" => "admin",
    "member.contact_revealed" => "admin",
    "account.invitation_sent" => "admin",
    "user.role_changed" => "super_admin",
    "user.login_email_changed" => "super_admin",
    "user.updated" => "super_admin",
    "people.account_merged" => "super_admin",
    "person.archived" => "super_admin",
    "user.account_closed" => "super_admin",
    "person.restored" => "super_admin",
    "person.purged" => "super_admin",
    "import.completed" => "super_admin",
    "stored_data.deleted" => "super_admin",
    "stored_data.purged" => "super_admin",
    "feature_flag.switched" => "super_admin"
  }.freeze

  AUDIENCES = %w[admin super_admin].freeze

  # Clés de payload qui désignent l'auteur, par ordre de préférence. Sinon : Current.user.
  ACTOR_KEYS = %i[actor_id recorded_by_id changed_by_id updated_by_id created_by_id deleted_by_id restored_by_id invited_by_id].freeze
  # Enregistrés seulement quand le payload nomme un membre de l'équipe : l'invitation partie d'une
  # inscription publique ou d'une demande depuis la page de connexion n'est pas une action d'équipe.
  STAFF_ONLY_EVENTS = %w[account.invitation_sent].freeze
  # Clés qui désignent la fiche concernée.
  PERSON_KEYS = %i[person_id target_person_id payer_id].freeze
  # Jamais stocké, à n'importe quel niveau du payload.
  SECRET_KEY = /password|digest|token|secret/i

  belongs_to :actor, class_name: "User", optional: true
  belongs_to :person, optional: true

  validates :event, inclusion: { in: EVENTS.keys }
  validates :audience, inclusion: { in: AUDIENCES }

  scope :recent, -> { order(created_at: :desc, id: :desc) }
  # Les admins voient le travail courant ; les super admins voient tout.
  scope :visible_to, ->(user) { user.super_admin? ? all : where(audience: "admin") }

  def self.events_visible_to(user)
    user.super_admin? ? EVENTS.keys : EVENTS.select { |_name, audience| audience == "admin" }.keys
  end
  scope :expired, -> { where(created_at: ...RETENTION.ago) }

  # Une entrée du journal ne doit jamais faire échouer l'action qu'elle trace.
  def self.record_event(name, payload)
    return unless EVENTS.key?(name)

    payload = payload.to_h.symbolize_keys
    named_actor_id = payload.values_at(*ACTOR_KEYS).compact.first
    return if named_actor_id.nil? && STAFF_ONLY_EVENTS.include?(name)

    create!(
      event: name,
      audience: EVENTS.fetch(name),
      actor_id: named_actor_id || Current.user&.id,
      person_id: payload.values_at(*PERSON_KEYS).compact.first,
      data: clean(payload.except(*ACTOR_KEYS, *PERSON_KEYS))
    )
  rescue StandardError => e
    Rails.logger.error("[JournalEntry] #{name} not recorded: #{e.class}: #{e.message}")
    nil
  end

  def self.purge_expired
    expired.delete_all
  end

  # Garde les valeurs simples (ids, montants, libellés, dates) ; retire les secrets et les objets.
  def self.clean(value)
    case value
    when Hash
      value.each_with_object({}) do |(key, item), kept|
        next if key.to_s.match?(SECRET_KEY)

        cleaned = clean(item)
        kept[key.to_s] = cleaned unless cleaned.equal?(SKIP)
      end
    when Array then value.map { |item| clean(item) }.reject { |item| item.equal?(SKIP) }
    when String, Numeric, true, false, nil then value
    when Date, Time, ActiveSupport::TimeWithZone then value.iso8601
    when Symbol then value.to_s
    else SKIP
    end
  end
  SKIP = Object.new.freeze
  private_class_method :clean
end
