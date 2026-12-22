# frozen_string_literal: true

class BugReportsController < ApplicationController
  allow_unauthenticated_access only: :create
  # Turned off while a page was still open: the button is still on screen, the server says no.
  before_action :ensure_bug_report_widget_enabled!, only: :create

  rate_limit to: 5, within: 15.minutes, only: :create,
              with: -> { respond_with_bug_report_error(I18n.t("bug_reports.create.rate_limited")) }

  # Formulaire ouvert sans compte : chaque texte est coupé à une longueur raisonnable avant d'être gardé.
  # Les erreurs JS sont déjà bornées par BugReportSubmitter ; au-delà de cette taille, la liste coupée n'est
  # plus du JSON valide et elle est ignorée.
  NOTE_MAX_LENGTH = 5_000
  JS_ERRORS_MAX_LENGTH = 100_000
  URL_MAX_LENGTH = 2_000

  def create
    result = Support::BugReportSubmitter.new(
      note: params[:note].to_s.first(NOTE_MAX_LENGTH),
      page_url: (params[:page_url].presence || request.referer).to_s.first(URL_MAX_LENGTH).presence,
      user_agent: request.user_agent.to_s.first(URL_MAX_LENGTH).presence,
      person_id: current_user&.person_id,
      reporter_role: current_user&.system_role,
      device_type: params[:device_type],
      display_mode: params[:display_mode],
      viewport_width: params[:viewport_width],
      viewport_height: params[:viewport_height],
      js_errors_json: params[:js_errors].to_s.first(JS_ERRORS_MAX_LENGTH).presence,
      screenshot: params[:screenshot]
    ).call

    if result.success?
      render turbo_stream: turbo_stream.update("bug_report_modal_body",
        partial: "bug_reports/success")
    else
      respond_with_bug_report_error(result.message)
    end
  end

  private

  def ensure_bug_report_widget_enabled!
    return if bug_report_widget_enabled?

    respond_with_bug_report_error(I18n.t("bug_reports.create.disabled"))
  end

  def respond_with_bug_report_error(message)
    render turbo_stream: turbo_stream.update("bug_report_modal_body",
      partial: "bug_reports/form", locals: { note: params[:note], error: message })
  end
end
