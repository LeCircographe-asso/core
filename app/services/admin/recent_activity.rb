# frozen_string_literal: true

module Admin
  # « Activité récente » du tableau de bord : ce qui vient de se passer, toutes sources mêlées, du plus
  # récent au plus ancien. Réservations, comptes web et imports ne sortent que pour qui peut les ouvrir.
  # Ni montants ni corrections de paiement : ils sont dans le journal.
  class RecentActivity
    LIMIT = 8

    # record : ce qu'ouvre la ligne (Person, Event, RoomBooking ou ImportRun).
    Entry = Data.define(:kind, :at, :record, :details)

    def initialize(user:, limit: LIMIT)
      @user = user
      @limit = limit
    end

    # Chaque source donne au plus `limit` lignes : assez pour que le tri final soit juste.
    def call
      entries = memberships + contributions + people + events
      entries += room_bookings if FeatureFlag.enabled?(:room_booking) && user.can?("room_bookings.manage")
      entries += accounts if sees_accounts?
      entries += imports if user.can?("imports.run")
      entries.sort_by(&:at).last(limit).reverse
    end

    private

    attr_reader :user, :limit

    # Une adhésion ou cotisation arrêtée (paiement annulé, remplacée) est `inactive`.
    # Les adhésions importées n'ont pas de ligne à elles : un import en ajoute des centaines (voir #imports).
    def memberships
      latest(Membership.where.not(status: %i[pending inactive]).where.not(id: imported_membership_ids).joins(:person).merge(Person.active)
                       .includes(:person, :membership_type)).map do |membership|
        entry(:membership, membership, record: membership.person, name: membership.membership_type.name)
      end
    end

    def contributions
      latest(Contribution.where.not(status: :inactive).joins(:person).merge(Person.active)
                         .includes(:person, :contribution_formula)).map do |contribution|
        entry(:contribution, contribution, record: contribution.person, name: contribution.contribution_formula.name)
      end
    end

    # Une fiche avec adhésion a déjà sa ligne d'adhésion ; avec un compte, sa ligne de compte pour qui la voit.
    def people
      scope = Person.active.without_membership
      scope = scope.without_user_account if sees_accounts?
      latest(scope).map { |person| entry(:person, person, record: person) }
    end

    def events
      latest(Event.all).map { |event| entry(:event, event, record: event, name: event.name) }
    end

    def room_bookings
      latest(RoomBooking.all).map { |booking| entry(:room_booking, booking, record: booking, name: booking.project_name) }
    end

    def accounts
      latest(User.not_deleted.joins(:person).merge(Person.active).includes(:person)).map do |account|
        entry(:account, account, record: account.person)
      end
    end

    def imported_membership_ids
      PaymentLine.where(item_type: "Membership").joins(:payment)
                 .where(payments: { notes: PeopleReview::IMPORT_NOTE }).select(:item_id)
    end

    # Une ligne par import, avec le nombre d'adhésions ajoutées.
    def imports
      added = ImportRow.where(status: ImportRow::ADDED)
      runs = latest(ImportRun.completed.where(id: added.select(:import_run_id)))
      counts = added.where(import_run: runs).group(:import_run_id).count
      runs.map { |run| entry(:import, run, record: run, count: counts[run.id]) }
    end

    def sees_accounts?
      user.can?("accounts.manage")
    end

    def latest(scope)
      scope.order(created_at: :desc, id: :desc).limit(limit).to_a
    end

    def entry(kind, source, record:, **details)
      Entry.new(kind:, at: source.created_at, record:, details:)
    end
  end
end
