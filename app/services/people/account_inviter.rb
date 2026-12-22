# frozen_string_literal: true

module People
  # Envoie le lien « Activer mon espace » à l'email de la fiche (docs/domain/happy_path_flows.md §9) et
  # horodate l'envoi (la fiche membre affiche « invitation envoyée le … »). Point d'entrée unique :
  # fiche membre, comptoir, inscription publique et demande depuis la page de connexion.
  class AccountInviter
    Result = Struct.new(:success?, :message, keyword_init: true)

    # `newsletter` : la personne a coché la newsletter en s'inscrivant ; la case sera pré-cochée à l'activation.
    def initialize(person:, invited_by: nil, newsletter: false)
      @person = person
      @invited_by = invited_by
      @newsletter = newsletter
    end

    def call
      return Result.new(success?: false, message: I18n.t("account_activations.inviter.unavailable")) unless person.can_activate_account?

      (newsletter ? AccountActivationMailer.invite(person, newsletter: true) : AccountActivationMailer.invite(person)).deliver_later
      # Horodatage seul : une fiche importée imparfaite ne doit pas bloquer l'envoi.
      person.touch(:account_invitation_sent_at) # rubocop:disable Rails/SkipsModelValidations
      ActiveSupport::Notifications.instrument("account.invitation_sent", person_id: person.id, invited_by_id: invited_by&.id)
      Result.new(success?: true, message: I18n.t("account_activations.inviter.sent", email: person.email))
    end

    private

    attr_reader :person, :invited_by, :newsletter
  end
end
