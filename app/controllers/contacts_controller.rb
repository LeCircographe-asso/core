# frozen_string_literal: true

# Formulaire de contact public (lot 2, C1–C4) : le message est enregistré, puis l'équipe est notifiée.
class ContactsController < ApplicationController
  allow_unauthenticated_access only: :create
  rate_limit to: 5, within: 1.hour, only: :create, with: -> { respond_with_error(t("contacts.create.rate_limited")) }

  # Champ invisible : seul un robot le remplit.
  HONEYPOT_FIELD = :website

  def create
    return respond_with_success if params[HONEYPOT_FIELD].present?

    @contact_message = ContactMessage.new(contact_params)
    return respond_with_error(@contact_message.errors.full_messages.to_sentence) unless @contact_message.save

    notify_team
    respond_with_success
  end

  private

  def contact_params
    params.permit(:name, :email, :category, :message).to_h.symbolize_keys
          .then { |attrs| { name: attrs[:name], email: attrs[:email], category: attrs[:category], body: attrs[:message] } }
  end

  # Sans adresse configurée ou si la mise en file échoue (Active Job renvoie false sur EnqueueError,
  # sans lever), le message reste dans la boîte admin : on le signale sans échouer ni dupliquer.
  def notify_team
    return log_kept_in_inbox("no CONTACT_EMAIL_* configured") unless @contact_message.recipient_email
    return if ContactMailer.new_message(@contact_message).deliver_later

    log_kept_in_inbox("notification could not be enqueued")
  end

  def log_kept_in_inbox(reason)
    Rails.logger.error("[ContactsController] #{reason}: contact message ##{@contact_message.id} kept in the admin inbox only")
  end

  def form_values
    return {} unless @contact_message

    { name: @contact_message.name, email: @contact_message.email, category: @contact_message.category, message: @contact_message.body }
  end

  def respond_with_success
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.update("contact_form", partial: "pages/contact/form_inner", locals: { contact: {}, status: :success })
      end
      format.html { redirect_to page_path("contact_us"), notice: t("contacts.create.sent_notice") }
    end
  end

  def respond_with_error(message)
    respond_to do |format|
      format.turbo_stream do
        flash.now[:alert] = message
        # Le flash vit hors du frame du formulaire : les deux sont mis à jour dans la même réponse.
        render turbo_stream: [
          turbo_stream.update("contact_form", partial: "pages/contact/form_inner", locals: { contact: form_values, status: :error }),
          turbo_stream.replace(ProfileSectionDomIds::FLASH_FRAME, partial: "shared/flash")
        ]
      end
      format.html { redirect_to page_path("contact_us"), alert: message }
    end
  end
end
