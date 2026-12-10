# frozen_string_literal: true

# Lien du menu correspondant à la page en cours, calculé côté serveur (remplace l'ancien
# nav_active_controller.js). À combiner avec class_names dans les vues :
#   class: class_names("block py-2", "nav-active-link" => nav_link_active?(page_path("about"), section: true))
#
# Les liens vers une ancre (#le-cirque…) ne sont jamais actifs : le serveur ne voit pas l'ancre.
module NavigationHelper
  # section: true → actif aussi sur les pages en dessous (/about/… pour /about).
  def nav_link_active?(path, section: false)
    current = request.path
    return true if current == path
    return false unless section && path != "/"

    current.start_with?("#{path.chomp('/')}/")
  end
end
