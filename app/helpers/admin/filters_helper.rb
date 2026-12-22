# frozen_string_literal: true

module Admin
  module FiltersHelper
    # Filtre d'une liste de l'admin, en pastille. Celui en cours est violet, la couleur de ce qui est
    # actif partout sur le site (docs/design/color_system.md).
    def admin_filter_link(label, path, current:, count: nil)
      colors = current ? "border-brand-accent bg-brand-accent text-white" : "border-brand-primary/40 bg-white text-brand-primary hover:bg-brand-primary/10"
      link_to path, class: "inline-flex min-h-11 shrink-0 items-center gap-2 whitespace-nowrap rounded-full border px-3 text-sm font-medium sm:min-h-9 #{colors}",
                    aria: { current: ("true" if current) } do
        safe_join([ label, (tag.span(count, class: "text-xs tabular-nums") if count) ].compact, " ")
      end
    end
  end
end
