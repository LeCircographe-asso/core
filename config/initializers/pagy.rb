# frozen_string_literal: true

# Pagy 43: the app renders its own links (admin/shared/_pagination), so only the page size is set here.
# A page past the last one is served empty, with a link back.
Pagy::OPTIONS[:limit] = 25
Pagy::OPTIONS.freeze
