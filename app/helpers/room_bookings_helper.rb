# frozen_string_literal: true

module RoomBookingsHelper
  ROOM_BOOKING_STATUS_CLASSES = {
    "received" => "bg-amber-100 text-amber-800",
    "in_discussion" => "bg-blue-100 text-blue-800",
    "option" => "bg-purple-100 text-purple-800",
    "confirmed" => "bg-green-100 text-green-800"
  }.freeze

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

  # Quand la salle est prise : la seule partie visible des bénévoles.
  def room_booking_schedule(booking)
    {
      RoomBooking.human_attribute_name(:dates) => room_booking_dates(booking),
      RoomBooking.human_attribute_name(:hours) => room_booking_hours(booking),
      RoomBooking.human_attribute_name(:days) => room_booking_special_days(booking)
    }.compact
  end
end
