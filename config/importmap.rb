# frozen_string_literal: true

# Pin npm packages by running ./bin/importmap

pin "application"
pin "@hotwired/turbo-rails", to: "turbo.min.js"
pin "@hotwired/stimulus", to: "stimulus.min.js"
pin "@hotwired/stimulus-loading", to: "stimulus-loading.js"
pin_all_from "app/javascript/controllers", under: "controllers"
pin "home_animations", to: "home_animations.js"
# Lourds et rares : jamais préchargés. Trix (~520 Ko) seulement dans les formulaires à texte riche
# (rich_text_editor, shared/_rich_text_editor_js), Leaflet (~160 Ko) importé à la demande par map_controller.
pin "trix", preload: false
pin "@rails/actiontext", to: "actiontext.esm.js", preload: false
pin "rich_text_editor", to: "rich_text_editor.js", preload: false
pin "global_animations", to: "global_animations.js"
pin "public_animations", to: "public_animations.js"
pin "turbo_page_reveal", to: "turbo_page_reveal.js"
pin "confirm_modal", to: "confirm_modal.js"
pin "modal_dialogs", to: "modal_dialogs.js"
pin "turbo_frame_missing", to: "turbo_frame_missing.js"
pin "audience", to: "audience.js"
pin "leaflet", preload: false # @1.9.4
# GSAP 3 — bundle ESM unique (Propshaft + imports relatifs multi-fichiers = 404 sans bundle).
# Régénérer : bundle exec rake gsap:bootstrap (npx esbuild)
pin "lib/gsap/register", to: "gsap-bootstrap.js", preload: false
pin "lib/gsap/animation_prefs", to: "lib/gsap/animation_prefs.js"
