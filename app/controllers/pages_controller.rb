# frozen_string_literal: true

class PagesController < ApplicationController
  skip_before_action :require_authentication
  skip_consent_check
  include OpeningHoursHelper

  layout "application"

  # Matches app/views/pages/*.html.erb (slug must not be user-controlled for render path).
  # circus_details/graphic_arts_details n'y figurent plus : PUBLIC_PAGES (config/routes.rb)
  # ne route jamais vers ces page_id, seul le legacy /pages/:id les redirige directement
  # vers /association#le-cirque et /association#les-arts-graphiques sans jamais atteindre
  # ce contrôleur.
  ALLOWED_PAGE_IDS = %w[
    about association become_member contact_us faq gallery
    news newsletter_unsubscribe_success privacy_policy terms white_page
  ].freeze

  # Pages that show the opening hours (and the exceptional closure ribbon).
  OPENING_HOURS_PAGE_IDS = %w[become_member contact_us faq].freeze

  def show
    page_id = params[:id].to_s
    raise ActiveRecord::RecordNotFound unless ALLOWED_PAGE_IDS.include?(page_id)

    if OPENING_HOURS_PAGE_IDS.include?(page_id)
      @opening_hours = current_opening_hours
      @exceptional_closure = current_exceptional_closure
    end

    if params[:id] == "news"
      @upcoming_events = Event.published.upcoming.by_date.limit(6)
      @past_events = Event.published.past.order(date: :desc).limit(6)
      @latest_posts = Blog.published.latest_first.limit(6) if FeatureFlag.enabled?(:blog)
      # Même repli que la page galerie (voir plus bas) : vraies photos si la
      # galerie a été peuplée, sinon le pool d'images génériques existant.
      # Albums publiés seulement, tirés au hasard par la base.
      @news_carousel_photos = GalleryPhoto.publicly_visible.with_attached_image.random_sample(12).to_a
    end

    if params[:id] == "contact_us"
      @contact = {}
    end

    if params[:id] == "become_member"
      @avant_visite_faqs = Faq.by_label("avant_visite")
      @membership_prices = current_membership_prices
      @group_offers = GroupOffer.current_versions.ordered.group_by(&:membership_category_id)
      # La séance seule, les carnets, puis les formules illimitées de la plus courte à la plus longue.
      @contribution_formulas = ContributionFormula.for_circus_members.current_versions.includes(:rate).sort_by do |formula|
        kind = [ formula.single_session?, formula.pack? ].index(true) || 2
        [ kind, formula.length_in_days, formula.sessions_count.to_i, *formula.rate.public_order, formula.id ]
      end
    end

    if params[:id] == "faq"
      @membership_prices = current_membership_prices
      # Toutes les catégories sur une seule page (avant_visite y compris, en plus de /adhesion),
      # dans l'ordre d'un parcours de visiteur ; les catégories vides ne sont pas affichées.
      faqs = Faq.ordered.group_by(&:label)
      @faq_groups = Faq::PAGE_ORDER.filter_map { |label| [ label, faqs[label] ] if faqs[label].present? }
    end

    if params[:id] == "about"
      # A new order at each visit, so that nobody is always first.
      @board_members = BoardMember.all.shuffle
      @partners = Partner.all.shuffle
      @milestones = Milestone.visible.chronological.with_attached_photo
    end

    # Mélangé à chaque chargement (comme l'ancien pool statique) — l'admin
    # gère quelles photos existent, pas leur ordre d'affichage.
    # Formulaire de contact pré-rempli pour un compte connecté (C8).
    if params[:id] == "contact_us" && authenticated?
      @contact = { name: Current.user.person.full_name, email: Current.user.email_address }
    end

    if params[:id] == "gallery"
      # Cartes d'album : couverture et nombre de photos, sans charger toutes les photos de chaque album.
      @gallery_albums = GalleryAlbum.published.ordered.to_a
      @album_photo_counts = GalleryPhoto.where(gallery_album_id: @gallery_albums.map(&:id)).group(:gallery_album_id).count
      @album_covers = GalleryPhoto.album_covers(@gallery_albums).with_attached_image.index_by(&:gallery_album_id)
      @gallery_photos = GalleryPhoto.publicly_visible.with_attached_image.random_sample(18).to_a
    end

    render template: "pages/#{page_id}"
  end

  private

  # { adhésion => ses prix en vente }, le tarif de base en premier.
  def current_membership_prices
    MembershipType.current_versions.includes(:membership_category, :rate)
                  .sort_by { |type| [ type.membership_category.rank, type.membership_category_id, *type.rate.public_order ] }
                  .group_by(&:membership_category)
  end
end
