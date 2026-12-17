# frozen_string_literal: true

module Admin
  # Entrées et groupes du menu latéral. Un groupe est un <details> natif : fermé, sauf sur une de ses pages.
  module SidebarHelper
    # live_badge: the counter is refreshed without reloading the page (see BroadcastsSidebarBadge).
    def sidebar_link(label, path, icon:, also: [], badge: 0, live_badge: nil)
      badge_tag = live_badge ? sidebar_badge_slot(live_badge, badge) : (sidebar_badge(badge) if badge.positive?)
      tag.li do
        link_to path, class: "sidebar-link flex items-center", title: label, aria: { current: nav_current(path, also:) } do
          safe_join([ sidebar_icon(icon), sidebar_text(label), badge_tag ].compact)
        end
      end
    end

    # Always on the page, empty at zero, so that a broadcast has something to replace.
    def sidebar_badge_slot(key, count)
      tag.span(id: BroadcastsSidebarBadge.target(key), class: "sidebar-text ml-auto") do
        tag.span(count, class: SIDEBAR_BADGE_PILL) if count.positive?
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

    SIDEBAR_BADGE_PILL = "rounded-full bg-brand-accent px-2 text-xs font-semibold text-white"

    def sidebar_badge(count)
      tag.span(count, class: "sidebar-text ml-auto #{SIDEBAR_BADGE_PILL}")
    end
  end
end
