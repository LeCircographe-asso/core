# frozen_string_literal: true

module PaginationHelper
  # Pages to link around the current one, for admin/shared/_pagination: the first, the last,
  # two on each side, and :gap where pages are skipped. The current page is a String.
  # e.g. page 6 of 20: [1, :gap, 4, 5, "6", 7, 8, :gap, 20]
  def pagination_series(pagy, around: 2)
    center = [ pagy.page, pagy.last ].min # a page past the last one (served empty) centers on the last
    window = ((center - around)..(center + around)).to_a
    pages = [ 1, *window, pagy.last ].select { |page| page.between?(1, pagy.last) }.uniq.sort

    pages.each_with_index.flat_map do |page, index|
      item = page == pagy.page ? page.to_s : page
      index.positive? && page - pages[index - 1] > 1 ? [ :gap, item ] : [ item ]
    end
  end
end
