# frozen_string_literal: true

module ApplicationHelper
  include MembershipCardHelper

  # `offer_permission` : ce qu'on vend sur cet écran décide qui peut l'offrir (People::OfferPolicy).
  def payment_method_options(include_pending: false, include_unknown: false, offer_permission: "items.offer")
    options = [
      [ t("payment_methods.cash", default: "Espèces"), "cash" ],
      [ t("payment_methods.card", default: "Carte bancaire"), "card" ],
      [ t("payment_methods.cheque", default: "Chèque"), "cheque" ],
      [ t("payment_methods.transfer", default: "Virement"), "transfer" ]
    ]
    options << [ t("payment_methods.offered", default: "Offert"), "offered" ] if current_user&.can?(offer_permission)
    options << [ t("payment_methods.pending", default: "À payer plus tard"), "pending" ] if include_pending
    options << [ t("payment_methods.unknown"), "unknown" ] if include_unknown
    options
  end

  # « lea@exemple.fr » -> « l***@exemple.fr » : confirme l'adresse sans l'exposer.
  # 1 €, 7,50 € : montants affichés à la française (les prix sont stockés en centimes).
  def euros(cents)
    cents = cents.to_i
    number_to_currency(cents / 100.0, unit: "€", separator: ",", delimiter: " ", format: "%n %u", precision: (cents % 100).zero? ? 0 : 2)
  end

  def mask_email(email)
    local, domain = email.to_s.split("@", 2)
    return email.to_s if local.blank? || domain.blank?

    "#{local.first}***@#{domain}"
  end

  def room_booking_enabled?
    FeatureFlag.enabled?(:room_booking)
  end

  def blog_enabled?
    FeatureFlag.enabled?(:blog)
  end

  def public_registration_enabled?
    FeatureFlag.enabled?(:public_registration)
  end

  def google_sign_in_enabled?
    FeatureFlag.enabled?(:google_sign_in)
  end

  HERO_IMAGE_ASSIGNMENTS_REQUEST_KEY = "_circographe.hero_image_assignments"
  HERO_IMAGE_POOL_REQUEST_KEY = "_circographe.hero_image_pool"

  # Ces deux cartes se retrouvent côte à côte (page Association) ou sur plusieurs pages
  # (page Nos activités) : une photo fixe et cohérente évite de laisser penser que
  # la page a changé à chaque navigation, contrairement au tirage aléatoire du pool.
  FIXED_HERO_IMAGES = {
    association_circus_card: "hero_01.webp",
    association_graphics_card: "hero_02.webp"
  }.freeze

  # The association running this installation (config/association.yml).
  def association
    AssociationProfile
  end

  def current_user
    return unless authenticated?

    Current.user
  end

  def authorized_roles
    %i[admin super_admin]
  end

  def admin_view?
    authenticated? && authorized_roles.include?(Current.user.system_role)
  end

  def render_card_component(title:, description:, image:, alt_text:, link:, button_text:)
    render partial: "shared/card",
           locals: { title: title,
                     description: description,
                     image: image,
                     alt_text: alt_text,
                     link: link,
                     button_text: button_text }
  end

  def render_card_component_reverse(title:, description:, image:, alt_text:, link:, button_text:)
    render partial: "shared/card_reverse",
           locals: { title: title,
                     description: description,
                     image: image,
                     alt_text: alt_text,
                     link: link,
                     button_text: button_text }
  end

  def flash_class(level)
    case level.to_sym
    when :notice, :success
      "bg-green-100 border-green-400 text-green-700"
    when :alert, :error
      "bg-red-100 border-red-400 text-red-700"
    when :warning
      "bg-yellow-100 border-yellow-400 text-yellow-700"
    else
      "bg-blue-100 border-blue-400 text-blue-700"
    end
  end

  def active_class(path)
    current_page?(path) ? "bg-gray-900 text-white" : "text-gray-300 hover:bg-gray-700 hover:text-white"
  end

  def format_phone_number(phone)
    return "Non renseigné" if phone.blank?

    # Format: +33 6 12 34 56 78
    phone.gsub(/(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})/, '\1 \2 \3 \4 \5')
  end

  def hero_image(identifier = :default)
    assignments = hero_image_assignments_storage
    return assignments[identifier] if assignments.key?(identifier)

    images = hero_image_pool
    fallback = fallback_hero_image(images)
    fixed = FIXED_HERO_IMAGES[identifier]
    assignments[identifier] = (fixed if fixed && images.include?(fixed)) || images.sample || fallback
  end

  # `sizes` of an image that takes half of a public page. Past the page width (.page-container,
  # components/layout.css) the image stops growing: "50vw" would fetch the 1800px file for nothing.
  def half_page_image_sizes
    "(min-width: 2000px) 720px, (min-width: 1152px) 576px, (min-width: 768px) 50vw, 100vw"
  end

  # image_tag with the 800px copy from app/assets/images/small, when there is one, so that phones
  # do not download the 1800px original. `sizes` is the displayed width (HTML syntax).
  def responsive_image_tag(source, sizes: "100vw", **options)
    small = "small/#{source}"
    return image_tag(source, **options) unless source.is_a?(String) && source.start_with?("hero_") && asset_available?(small)

    image_tag(source, srcset: { small => "800w", source => "1800w" }, sizes: sizes, **options)
  end

  def available_hero_images(except: [])
    exclusions = Array(except).map(&:to_s)
    pool = hero_image_pool.reject { |image| exclusions.include?(image.to_s) }
    return pool if pool.any?

    fallback = fallback_hero_image
    fallback && exclusions.exclude?(fallback.to_s) ? [ fallback ] : []
  end

  # Filenames under app/assets/images/ (same pool as hero_image). Sorted for stable order.
  # Swiper receives several slides but only the first image uses eager loading.
  def news_carousel_image_sources(limit: 12)
    max_slides = limit.to_i.clamp(1, 24)
    hero_image_pool.uniq.sort.take(max_slides)
  end

  def asset_available?(logical_path)
    return false if logical_path.blank?

    if (assembly = Rails.application.assets).respond_to?(:load_path) && assembly.load_path.find(logical_path).present?
      return true
    end

    asset_full_path = Rails.root.join("app/assets/images", logical_path)
    asset_full_path.exist?
  rescue StandardError
    false
  end

  private

  def hero_image_assignments_storage
    raise "hero_image_* helpers require request" unless request.respond_to?(:env)

    request.env[HERO_IMAGE_ASSIGNMENTS_REQUEST_KEY] ||= {}
  end

  def hero_image_pool
    raise "hero_image_* helpers require request" unless request.respond_to?(:env)

    request.env[HERO_IMAGE_POOL_REQUEST_KEY] ||= begin
      files = Rails.root.glob("app/assets/images/hero_*.webp").map { |path| File.basename(path) }
      files.select! { |file| asset_available?(file) }
      fallback = fallback_hero_image(files)
      files << fallback if fallback && files.exclude?(fallback)
      files
    end
  end

  def fallback_hero_image(existing = nil)
    candidate = "hero_01.webp"
    return candidate if (existing || hero_image_pool_without_cache).include?(candidate)

    asset_available?(candidate) ? candidate : existing&.first
  end

  def hero_image_pool_without_cache
    Rails.root.glob("app/assets/images/hero_*.webp").map { |path| File.basename(path) }
  end
end
