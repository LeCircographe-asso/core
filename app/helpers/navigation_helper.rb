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

  # Valeur d'aria-current pour une entrée de menu : "page" si la page en cours est ce chemin
  # ou une page en dessous, nil sinon (l'attribut n'est alors pas rendu).
  # also: autres chemins rattachés à cette entrée (pages ouvertes depuis un hub).
  def nav_current(path, also: [])
    "page" if [ path, *also ].any? { |candidate| nav_link_active?(candidate, section: true) }
  end

  # Menu public : une seule liste pour l'ordinateur et le téléphone, pour qu'ils disent la même chose.
  # children : sous-menu, libellé => chemin. Le premier est la page de la rubrique elle-même.
  def public_menu
    @public_menu ||= [
      { label: t("views.shared.navbar.place"), path: page_path("association"), children: {
        t("views.shared.navbar.place_overview") => page_path("association"),
        t("views.shared.navbar.circus") => page_path("association", anchor: "le-cirque"),
        t("views.shared.navbar.graphic_arts") => page_path("association", anchor: "les-arts-graphiques"),
        t("views.shared.navbar.how_it_works") => page_path("association", anchor: "fonctionnement")
      } },
      { label: t("views.shared.navbar.activities"), path: page_path("news"), children: {
        t("views.shared.navbar.programme") => page_path("news"),
        t("views.shared.navbar.photo_gallery") => page_path("gallery")
      } },
      { label: t("views.shared.navbar.join"), path: page_path("become_member") },
      { label: t("views.shared.navbar.about"), path: page_path("about"), children: {
        t("views.shared.navbar.association") => page_path("about"),
        t("views.shared.navbar.contact") => page_path("contact_us")
      } },
      { label: t("views.shared.navbar.faq"), path: page_path("faq") }
    ]
  end

  # Rubrique en couleur : sa page, une page de son sous-menu, ou une page en dessous (/galerie/un-album).
  def menu_entry_active?(entry)
    [ entry[:path], *entry[:children]&.values ].any? { |path| nav_link_active?(path, section: true) }
  end

  def mobile_menu_link(label, path)
    active = nav_link_active?(path)
    link_to label, path, aria: { current: ("page" if active) },
                         class: class_names("mobile-nav-link", "text-brand-primary font-semibold bg-brand-primary/5": active)
  end
end
