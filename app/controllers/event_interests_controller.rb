# frozen_string_literal: true

# Bouton « Je suis intéressé » : un like par compte web, rien de plus.
class EventInterestsController < ApplicationController
  before_action :set_event

  # Where "Ça m'intéresse (se connecter)" leads a visitor: signing in is asked first, and brings back here,
  # then to the event, where the button waits. Nothing is ticked on the member's behalf.
  def new
    redirect_to @event
  end

  def create
    return redirect_to(@event, alert: t(".event_over")) if @event.over?

    @interest = current_user.event_interests.build(event: @event)

    if @interest.save
      redirect_to @event, notice: t(".interest_added")
    else
      redirect_to @event, alert: t(".interest_error")
    end
  end

  def destroy
    @interest = current_user.event_interests.find_by(event: @event)

    if @interest&.destroy
      redirect_to @event, notice: t(".interest_removed"), status: :see_other
    else
      redirect_to @event, alert: t(".interest_remove_error"), status: :see_other
    end
  end

  private

  # Même règle que EventsController#show : un brouillon n'existe pas pour le public.
  def set_event
    @event = Event.find_by_param!(params[:id] || params[:event_id])
    raise ActiveRecord::RecordNotFound if @event.draft? && !current_user&.can_access_admin_zone?
  end
end
