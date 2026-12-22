# frozen_string_literal: true

require 'rails_helper'

# Garde-fou contenu UI (audit 2026-05).
#
# Vérifie :
#   - les libellés tarifs publics (cohérence avec docs/glossary.md + seeds)
#   - l'absence des termes legacy/non canoniques retirés de l'audit
#   - la non-prolifération de la carte embarquée (centralisée sur contact_us, Leaflet)
#
# Si un de ces tests casse : soit le contenu a évolué de manière intentionnelle
# (mettre à jour le test + docs), soit une régression de vocabulaire est arrivée.
RSpec.describe 'Public pages content', type: :request do
  describe 'GET /pages/become_member' do
    it "shows the prices before the reasons to join" do
      get adhesion_path

      headings = Nokogiri::HTML(response.body).css("#tarifs h2").map(&:text)
      expect(headings).to eq(%w[memberships contributions why].map { |key| I18n.t("views.pages.become_member.#{key}.heading") })
    end

    let!(:circus_membership_type) { create(:membership_type, category: 'circus', rate_kind: 'standard', price_cents: 1000) }

    before do
      create(:membership_type, category: 'circus', rate_kind: 'reduced', price_cents: 700)
      create(:contribution_formula, name: 'Journée', duration: 'day', price_cents: 400)
      create(:contribution_formula, name: 'Carnet de 10', duration: 'pack10', price_cents: 3000)
      create(:contribution_formula, name: 'Trimestriel', duration: 'trimester', price_cents: 6000)
      create(:contribution_formula, name: 'Annuel', duration: 'annual', price_cents: 12_000)
    end

    it 'does not round a price that has cents' do
      ContributionFormula.find_by!(sessions_count: 1).update!(price_cents: 450)

      get adhesion_path

      expect(response.body).to include('4,50 €')
    end

    it 'keeps the contributions listed after the circus membership changed price' do
      create(:membership, membership_type: circus_membership_type)
      circus_membership_type.create_price_change!(1100)

      get adhesion_path

      expect(response.body).to include('11 €', '30 €', '60 €', '120 €')
    end

    it 'affiche les tarifs canoniques et rejette les termes legacy', :aggregate_failures do
      get adhesion_path

      expect(response).to have_http_status(:success)
      expect(response.body).to include('Séance libre')
      expect(response.body).to include('Carnet 10 séances')
      expect(response.body).to include('Trimestre (3 mois)')
      expect(response.body).to include('Cotisation annuelle')
      expect(response.body).to include('30 €')
      expect(response.body).to include('60 €')
      expect(response.body).to include('120 €')
      expect(response.body).to include('Tarif réduit — 7 €')
      expect(response.body).to include('10 €')
      expect(response.body).not_to include('Adhésion soutien :')
      expect(response.body).not_to include('20 € / an')
      expect(response.body).not_to include('super soutiens')
      expect(response.body).not_to include('adhésion de soutien')
      expect(response.body).not_to include("souscrivant à l'adhésion soutien")
      expect(response.body).not_to include('data-controller="map"')
    end
  end

  describe 'GET /pages/faq' do
    it 'affiche la FAQ sans termes supprimés ni email direct', :aggregate_failures do
      get faq_path

      expect(response).to have_http_status(:success)
      expect(response.body).not_to include('Pourquoi on prend le temps de répondre')
      expect(response.body).not_to include('Lis-la comme une petite histoire')
      expect(response.body).to include('/contact#contact-form')
      expect(response.body).not_to include('contact@lecircographe.fr')
    end

    it "montre toutes les catégories sur une page, chaque question liable, sans catégorie vide", :aggregate_failures do
      Faq.create!(label: "avant_visite", question: "Faut-il réserver ?", answer: "Non, viens aux heures d'ouverture.")
      Faq.create!(label: "general", question: "Horaires", answer: "Voir la page <a href=\"/contact\">Contact</a>.<script>alert(1)</script>")

      get faq_path

      body = response.body
      expect(body).to include("Avant de te déplacer", "Lieu &amp; horaires")
      expect(body).not_to include("Écrire &amp; proposer") # aucune question « contact » : groupe masqué
      expect(body).to include('href="#faq-avant-visite"', 'id="faq-avant-visite"')
      expect(body).to include('<details id="faut-il-reserver"', '<details id="horaires"')
      expect(body).to include('data-controller="faq-search"', 'type="search"')
      expect(body).to include('<a href="/contact">Contact</a>')
      expect(body).not_to include("<script>alert(1)</script>")
    end

    it "ouvre sur le premier thème et annonce le nombre de questions de chacun", :aggregate_failures do
      Faq.create!(label: "avant_visite", question: "Comment adhérer ?", answer: "Sur place.")
      2.times { |n| Faq.create!(label: "general", question: "Question #{n}", answer: "Réponse.") }

      get faq_path

      page = Nokogiri::HTML(response.body)
      expect(page.css(".faq-group").map { |group| [ group["id"], group.key?("data-shown") ] })
        .to eq([ [ "faq-avant-visite", true ], [ "faq-general", false ] ])
      expect(page.css('[data-faq-search-target="count"]').map(&:text)).to eq(%w[1 2])
    end

    describe "l'essentiel en haut de page" do
      include ActiveSupport::Testing::TimeHelpers

      let(:cards) { Nokogiri::HTML(response.body).css('[data-faq-search-target="essentials"] a').map { |card| card.text.squish } }

      it "reprend les horaires du jour, l'adresse et les tarifs du catalogue", :aggregate_failures do
        create(:membership_type, :basic, price_cents: 100)
        create(:membership_type, :circus, price_cents: 1200)
        create(:membership_type, :circus_reduced, price_cents: 800)

        travel_to(Time.zone.local(2026, 12, 16, 12)) { get faq_path } # un mercredi

        expect(cards.size).to eq(3)
        expect(cards[0]).to include("14:00 - 22:00")
        expect(cards[1]).to include(AssociationProfile.street)
        expect(cards[2]).to include("Dès 1 €", "Cirque 12 € · tarif réduit 8 €")
      end

      it "suit une adhésion ajoutée par un admin, sans compter celle d'un événement", :aggregate_failures do
        aerial = MembershipCategory.create!(name: "Aérien", description: "Tissu et trapèze", training_access: "open", rank: 20)
        create(:membership_type, membership_category: aerial, price_cents: 3000)
        create(:membership_type, :circus, price_cents: 1200)
        create(:membership_type, category: :event, price_cents: 50)

        get faq_path

        expect(cards.last).to include("Dès 12 €", "Cirque 12 € · Aérien 30 €")
      end

      it "dit quand revenir un jour de fermeture" do
        travel_to(Time.zone.local(2026, 12, 14, 12)) { get faq_path } # un lundi

        expect(cards[0]).to include("Fermé", "Prochaine ouverture : mardi, 14:00 - 22:00")
      end

      it "annonce une fermeture exceptionnelle" do
        ExceptionalClosure.current.update!(active: true, label: "Vacances", ends_on: Date.new(2027, 1, 4))

        travel_to(Time.zone.local(2026, 12, 23, 12)) { get faq_path }

        expect(cards[0]).to include("Fermé", "Vacances jusqu'au 4 janvier")
      end

      it "se passe de la carte des tarifs tant que le catalogue est vide" do
        get faq_path

        expect(cards.size).to eq(2)
      end
    end

    it "garde une ancre unique quand deux questions donnent le même slug" do
      Faq.create!(label: "general", question: "Horaires", answer: "En semaine.")
      twin = Faq.create!(label: "general", question: "Horaires ?", answer: "Et le week-end.")

      get faq_path

      expect(response.body).to include('<details id="horaires"', %(<details id="horaires-#{twin.id}"))
    end
  end

  describe 'GET /pages/news' do
    it 'affiche les actualités sans doublons de navigation', :aggregate_failures do
      get actualites_path

      expect(response).to have_http_status(:success)
      expect(response.body).not_to include('data-tabs-name-value="horaires"')
      expect(response.body).not_to include("Abonne-toi à la newsletter")
    end

    it "shows the next event as a poster and one more, no further", :aggregate_failures do
      create(:event, :workshop, status: :published, name: "Cabaret", date: 2.days.from_now, price_cents: 800)
      create(:event, status: :published, name: "Spectacle", date: 5.days.from_now)
      create(:event, status: :published, name: "Plus tard", date: 9.days.from_now)
      create(:event, status: :draft, name: "Secret", date: 1.day.from_now)

      get actualites_path

      panel = Nokogiri::HTML(response.body).at_css("#news-panel-avenir")
      expect(panel.at_css(".event-poster").text.squish).to include("Cabaret", I18n.t("events.categories.workshop"), "8,00 €")
      expect(panel.css("h3").map { |title| title.text.strip }).to eq([ "Spectacle" ])
      expect(response.body).not_to include("Plus tard")
      expect(response.body).not_to include("Secret")
      expect(panel.at_css(%(a[href="#{upcoming_events_path}"])).text.squish).to include(I18n.t("views.pages.news.events.all_upcoming"))
    end

    it "does not link to the full list when everything is already shown" do
      2.times { |index| create(:event, status: :published, date: (index + 2).days.from_now) }

      get actualites_path

      expect(response.body).not_to include(%(href="#{upcoming_events_path}"))
    end

    it "links to all the articles only when there are more than the six shown", :aggregate_failures do
      link = %(href="#{newsletter_blogs_path}")
      create_list(:blog, 6)
      get actualites_path
      expect(response.body).not_to include(link)

      create(:blog)
      get actualites_path
      expect(response.body).to include(link)
    end

    it "keeps the last two past events, and says so when nothing is planned", :aggregate_failures do
      3.times { |index| create(:event, status: :published, name: "Souvenir #{index}", date: (index + 1).weeks.ago) }

      get actualites_path

      page = Nokogiri::HTML(response.body)
      expect(page.css("#news-panel-passes h3").map { |title| title.text.strip }).to eq([ "Souvenir 0", "Souvenir 1" ])
      expect(page.at_css("#news-panel-avenir").text.squish).to include(I18n.t("views.shared.events.empty"))
      expect(page.at_css("#news-panel-avenir a")["href"]).to eq("#newsletter-footer")
    end

    it "keeps the anchors the place page links to" do
      get actualites_path
      anchors = Nokogiri::HTML(response.body).css("[id]").pluck("id")

      get page_path("association")
      links = Nokogiri::HTML(response.body).css("main a[href*='actualites#']").map { |link| link["href"].split("#").last }
      expect(links).to be_present
      expect(anchors).to include(*links)
    end
  end

  describe 'GET /pages/contact_us' do
    it 'affiche la carte et le formulaire de contact sans email public', :aggregate_failures do
      get contact_path

      expect(response).to have_http_status(:success)
      expect(response.body).to include('data-controller="map"')
      expect(response.body).to include('data-map-lat-value="43.6195896"')
      expect(response.body).to include('data-map-lng-value="1.4223463"')
      expect(response.body).to include('id="map"')
      expect(response.body).to include('id="contact-form"')
      expect(response.body).not_to include('contact@lecircographe.fr')
      expect(response.body).to include(AssociationProfile.address)
      expect(response.body).not_to include('Cartoucherie')
      expect(response.body).not_to include('Maurice Sarraut')
      expect(response.body).not_to include('Tram')
      expect(response.body).to include('id="horaires"')
    end
  end

  describe 'GET /pages/privacy_policy' do
    it "utilise l'email canonique RGPD", :aggregate_failures do
      get confidentialite_path

      expect(response).to have_http_status(:success)
      expect(response.body).to include('contact@lecircographe.fr')
      expect(response.body).not_to include('contact@circographe.fr')
    end
  end

  describe 'GET /' do
    it "n'embarque pas de carte (lien vers contact_us#map)", :aggregate_failures do
      get root_path

      expect(response).to have_http_status(:success)
      expect(response.body).not_to include('data-controller="map"')
    end
  end

  describe 'GET /pages/about' do
    it 'affiche les membres du CA et les partenaires depuis la base', :aggregate_failures do
      create(:board_member, name: 'Léa Martin', role: 'Présidente')
      create(:partner, name: 'La Grainerie', category: 'Lieu associé')

      get about_path

      expect(response).to have_http_status(:success)
      expect(response.body).to include('Léa Martin')
      expect(response.body).to include('La Grainerie')
    end

    it "n'affiche pas les sections CA/partenaires (carrousel vide) quand elles n'ont aucune donnée" do
      expect(BoardMember.count).to eq(0)
      expect(Partner.count).to eq(0)

      get about_path

      expect(response).to have_http_status(:success)
      expect(response.body).not_to include("Le Conseil d'administration")
      expect(response.body).not_to include('Partenaires &amp; soutiens')
      expect(response.body).not_to include('data-controller="milestones"')
    end

    describe 'les points de repère' do
      let(:panels) { Nokogiri::HTML(response.body).css('.milestones__panel') }

      it "les classe par année, sans ceux qui sont masqués, et ouvre l'année en cours", :aggregate_failures do
        year = Date.current.year
        create(:milestone, year: year + 1)
        create(:milestone, year: year - 1)
        create(:milestone, year: year, title: 'Saison active')
        create(:milestone, year: year - 2, title: 'Brouillon', visible: false)

        get about_path

        years = Nokogiri::HTML(response.body).css('.milestones__key').map(&:text)
        expect(years).to eq([ year - 1, year, year + 1 ].map(&:to_s))
        expect(response.body).not_to include('Brouillon')
        shown = panels.reject { |panel| panel.key?('hidden') }
        expect(shown.map { |panel| panel.at_css('h3').text }).to eq([ 'Saison active' ])
      end

      # Sous chaque photo, l'année sur fond vert : c'est elle qu'on voit si la photo manque.
      it "garde l'année sur fond uni sous la photo, avec ou sans photo", :aggregate_failures do
        create(:milestone, year: 2024)
        create(:milestone, :with_photo, year: 2025)

        get about_path

        expect(panels.map { |panel| panel.at_css('.milestones__big-year').text }).to eq(%w[2024 2025])
        expect(panels.map { |panel| panel.css('img').size }).to eq([ 0, 1 ])
        expect(panels.last.at_css('img')['alt']).to eq('')
      end

      it "s'affiche même si le fichier de la photo a disparu du disque" do
        milestone = create(:milestone, :with_photo)
        milestone.photo.blob.service.delete(milestone.photo.blob.key)

        get about_path

        expect(response).to have_http_status(:success)
      end
    end
  end

  describe 'GET /pages/association' do
    it "n'expose pas le CTA hero dupliqué", :aggregate_failures do
      get association_path

      expect(response).to have_http_status(:success)
      expect(response.body).not_to include('Comment adhérer')
    end

    it "propose un projet ou un coup de main, sans répéter l'adhésion", :aggregate_failures do
      get association_path

      links = Nokogiri::HTML(response.body).css("#fonctionnement a").pluck("href")
      expect(links).to eq([ page_path("contact_us", anchor: "contact-form"), page_path("contact_us", anchor: "horaires") ])
      expect(Nokogiri::HTML(response.body).css("main a[href='#{adhesion_path}']").size).to eq(2) # bandeau et dernier encart
    end

    it "finit sur l'invitation à adhérer" do
      get association_path

      invitation = Nokogiri::HTML(response.body).at_css("section[aria-labelledby=join-heading]")
      expect(invitation.at_css("h2").text).to eq("Allez viens, on va tartiner de la culture\u00A0!")
      expect(invitation.at_css("a")["href"]).to eq(page_path("become_member"))
    end
  end

  describe 'WCAG accessibility — pages publiques' do
    describe 'GET /' do
      it 'respecte les critères WCAG de base', :aggregate_failures do
        get root_path

        expect(response.body).to include('href="#main-content"')
        expect(response.body).to include('id="main-content"')
        expect(response.body).to include('leading-normal')
        expect(response.body).to include('for="user_email_address"')
        expect(response.body).to include('autocomplete="email"')
        expect(response.body).to include('focus-visible:ring-2')
        expect(response.body).to include('aria-hidden="true"')
        # Sous-menus de la navbar mobile : <details>/<summary> natifs (état ouvert/fermé annoncé par le navigateur).
        expect(response.body).to include('<summary class="mobile-nav-toggle accordion-summary">')
        # Horaires : une vraie liste, un jour par ligne. Une seule zone « contenu principal ».
        page = Nokogiri::HTML(response.body)
        expect(page.css('[data-hours-of]').pluck('data-hours-of')).to eq(%w[lundi mardi mercredi jeudi vendredi samedi dimanche])
        expect(page.css('#main-content').size).to eq(1)
      end
    end

    describe 'GET /pages/contact_us' do
      it 'respecte les critères WCAG formulaire', :aggregate_failures do
        get contact_path

        expect(response.body).to include('autocomplete="name"')
        expect(response.body).to include('autocomplete="email"')
        expect(response.body).to include('required="required"')
        expect(response.body).to include('ouvre dans un nouvel onglet')
      end
    end
  end
end
