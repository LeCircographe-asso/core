# frozen_string_literal: true

module Admin
  # Formulaires de l'admin (Admin::BaseController) : on y saisit la fiche d'une autre personne, donc les
  # gestionnaires de mots de passe (LastPass, 1Password, Dashlane) n'ont pas à y poser leur icône.
  # Un champ écrit sans `form.` (`text_field_tag`) passe lui-même `data: IGNORE_PASSWORD_MANAGERS`.
  class FormBuilder < ActionView::Helpers::FormBuilder
    IGNORE_PASSWORD_MANAGERS = { lpignore: "true", "1p-ignore": "true", form_type: "other" }.freeze

    %i[
      text_field email_field telephone_field phone_field number_field url_field search_field
      date_field datetime_field datetime_local_field month_field time_field text_area textarea
    ].each do |field|
      define_method(field) do |method, options = {}|
        super(method, options.merge(data: IGNORE_PASSWORD_MANAGERS.merge(options[:data] || {})))
      end
    end
  end
end
