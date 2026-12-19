# frozen_string_literal: true

module Admin
  # Écrire à quelqu'un depuis l'admin. Avec un compte Gmail commun (gmail_account, config/association.yml),
  # le lien ouvre un nouveau message dans cette boîte : toute l'équipe voit l'échange. Sans ce réglage,
  # il ouvre la messagerie par défaut de l'appareil.
  module TeamMailHelper
    def team_mail_to(email, label = email, subject:, **)
      account = AssociationProfile.gmail_account
      return mail_to(email, label, subject:, **) unless account

      query = { authuser: account, view: "cm", fs: 1, to: email, su: subject }.to_query
      link_to(label, "https://mail.google.com/mail/?#{query}", target: "_blank", rel: "noopener", **)
    end
  end
end
