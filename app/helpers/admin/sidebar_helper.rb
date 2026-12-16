# frozen_string_literal: true

module Admin
  # Entrées et groupes du menu latéral. Un groupe est un <details> natif : fermé, sauf sur une de ses pages.
  module SidebarHelper
    def sidebar_link(label, path, icon:, also: [], badge: 0)
      tag.li do
        link_to path, class: "sidebar-link flex items-center", title: label, aria: { current: nav_current(path, also:) } do
          safe_join([ sidebar_icon(icon), sidebar_text(label), (sidebar_badge(badge) if badge.positive?) ].compact)
        end
      end
    end

    # Rien si la personne n'a droit à aucune entrée du groupe.
    def sidebar_group(label, icon:, &)
      links = capture(&)
      return if links.blank?

      tag.details(class: "sidebar-group group", open: links.include?('aria-current="page"')) do
        safe_join([
          tag.summary(class: "sidebar-link flex items-center", title: label) do
            safe_join([ sidebar_icon(icon), sidebar_text(label),
                        tag.span(tag.i(class: "fas fa-chevron-right hidden-chevron text-xs group-open:rotate-90", aria: { hidden: true }),
                                 class: "sidebar-text ml-auto", data: { sidebar_target: "text" }) ])
          end,
          tag.ul(links, class: "sidebar-menu")
        ])
      end
    end

    private

    def sidebar_icon(icon) = tag.i(class: "fas fa-#{icon} sidebar-icon mr-2", aria: { hidden: true })

    def sidebar_text(label) = tag.span(label, class: "sidebar-text", data: { sidebar_target: "text" })

    def sidebar_badge(count)
      tag.span(count, class: "sidebar-text ml-auto rounded-full bg-brand-accent px-2 text-xs font-semibold text-white")
    end
  end
end
