# frozen_string_literal: true

module RoomBookingsHelper
  ROOM_BOOKING_STATUS_CLASSES = {
    "received" => "bg-amber-100 text-amber-800",
    "in_discussion" => "bg-blue-100 text-blue-800",
    "option" => "bg-purple-100 text-purple-800",
    "confirmed" => "bg-green-100 text-green-800"
  }.freeze

  # An email to a requester cannot leave: sending is off on this server, or only the team receives emails for now.
  def requester_emails_blocked?
    !ActionMailer::Base.perform_deliveries || MailAudienceGuard.team_only?
  end

  def requester_emails_blocked_note
    tag.p(t("admin.room_bookings.emails_blocked"), class: "mt-2 rounded-md bg-amber-50 px-3 py-2 text-sm text-amber-900")
  end

  def room_booking_status_badge(booking)
    tag.span(t("room_bookings.statuses.#{booking.status}"),
             class: "inline-flex rounded-full px-2 text-xs font-semibold leading-5 " \
                    "#{ROOM_BOOKING_STATUS_CLASSES.fetch(booking.status, 'bg-gray-100 text-gray-700')}")
  end

  def room_booking_dates(booking)
    return l(booking.starts_on, format: :long) if booking.starts_on == booking.ends_on

    t("room_bookings.date_range", from: l(booking.starts_on, format: :long), to: l(booking.ends_on, format: :long))
  end

  def room_booking_hours(booking)
    return t("room_bookings.hours_unknown") unless booking.daily_start_time && booking.daily_end_time

    "#{booking.daily_start_time.strftime('%H:%M')} – #{booking.daily_end_time.strftime('%H:%M')}"
  end

  def room_booking_special_days(booking)
    booking.days.map do |day|
      hours = day.unused? ? t("room_bookings.day_unused") : "#{day.start_time.strftime('%H:%M')} – #{day.end_time.strftime('%H:%M')}"
      "#{l(day.date, format: :long)} : #{hours}"
    end.join("\n").presence
  end

  # "La salle est réservée par … pendant cet événement", or nil. Said to the team only.
  def event_room_warning(event)
    return unless room_booking_enabled?

    names = RoomOccupancy.bookings_during(event).map { |booking| "#{booking.project_name} (#{t("room_bookings.statuses.#{booking.status}")})" }
    t("room_bookings.conflicts.event_side", names: names.to_sentence) if names.any?
  end

  def room_booking_conflict_label(conflict)
    name = case conflict.kind
    when :booking then "#{conflict.record.project_name} (#{t("room_bookings.statuses.#{conflict.record.status}")})"
    when :event then conflict.record.name
    end
    t("room_bookings.conflicts.#{conflict.kind}", name: name, dates: room_booking_conflict_dates(conflict.dates))
  end

  # Les premiers jours suffisent à se repérer sur une longue période.
  def room_booking_conflict_dates(dates, limit: 5)
    shown = dates.first(limit).map { |date| l(date, format: :short) }.join(", ")
    dates.size > limit ? t("room_bookings.conflicts.more_dates", dates: shown, count: dates.size - limit) : shown
  end

  # Paires libellé / valeur partagées par l'email à l'équipe et la fiche admin.
  def room_booking_summary(booking)
    room_booking_schedule(booking).merge(
      RoomBooking.human_attribute_name(:participants_count) => booking.participants_count,
      RoomBooking.human_attribute_name(:technical_needs) => booking.technical_needs.presence
    ).compact
  end

  # Quand la salle est prise : le récapitulatif court des emails de refus et d'annulation.
  def room_booking_schedule(booking)
    {
      RoomBooking.human_attribute_name(:dates) => room_booking_dates(booking),
      RoomBooking.human_attribute_name(:hours) => room_booking_hours(booking),
      RoomBooking.human_attribute_name(:days) => room_booking_special_days(booking)
    }.compact
  end

  # Planning : « 14:00 – 18:00 », la journée entière (heures à préciser pour une demande),
  # ou « dès 20:00 » pour un événement sans heure de fin.
  def room_planning_hours(entry)
    if entry.whole_day?
      return entry.kind == :booking ? t("room_bookings.hours_unknown") : t("admin.room_bookings.planning.whole_day")
    end

    from, to = [ entry.slot.from, entry.slot.to ].map { |minutes| format("%02d:%02d", minutes / 60, minutes % 60) }
    return t("admin.room_bookings.planning.from", time: from) if entry.kind == :event && entry.record.ends_at.nil?

    "#{from} – #{to}"
  end

  # Réservation tenue : couleur de son statut ; demande en cours : même couleur, en pointillés.
  def room_planning_entry_class(entry)
    case entry.kind
    when :booking
      colors = ROOM_BOOKING_STATUS_CLASSES.fetch(entry.record.status, "bg-gray-100 text-gray-700")
      "#{colors} border #{entry.record.holds_slot? ? 'border-transparent' : 'border-dashed border-current'}"
    when :event then "border border-gray-200 bg-white text-gray-900"
    else "border border-transparent bg-gray-100 text-gray-600"
    end
  end
end
