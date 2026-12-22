# frozen_string_literal: true

# Sentence shown to the person using the site when a service rescues an error.
# Technical details (class, SQL, ids) only go to the log.
module ErrorMessage
  def self.for(error)
    case error
    when ActiveRecord::RecordNotFound
      I18n.t("services.errors.record_not_found")
    when ActiveRecord::RecordInvalid
      error.record&.errors&.full_messages&.to_sentence.presence || I18n.t("services.errors.unexpected_error")
    else
      # `raise "…"` in our code is a business rule written for the user; subclasses (FrozenError…) are bugs.
      return error.message if error.instance_of?(RuntimeError)

      Rails.logger.error("[ErrorMessage] #{error.class}: #{error.message} #{error.backtrace&.first(5)&.join(' | ')}")
      I18n.t("services.errors.unexpected_error")
    end
  end
end
