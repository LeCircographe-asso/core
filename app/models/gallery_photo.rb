# frozen_string_literal: true

class GalleryPhoto < ApplicationRecord
  include AttachedImageValidatable

  WEB_MASTER_SIZE = 2048

  has_one_attached :image
  # HD original as uploaded, kept off the production volume (private bucket, never served publicly).
  has_one_attached :original, service: :archive
  belongs_to :created_by_user, class_name: "User", optional: true
  belongs_to :gallery_album, optional: true

  normalizes :caption, with: ->(value) { value.strip.presence }

  validates :image, presence: true
  validates :caption, length: { maximum: 200 }
  validate :validate_image

  before_validation :set_position, on: :create
  after_create_commit -> { GalleryPhotos::ArchiveOriginalJob.perform_later(self) }

  scope :ordered, -> { order(:position, :created_at) }
  # Quelques photos au hasard tirées par la base, sans charger toute la galerie.
  scope :random_sample, ->(count) { reorder(Arel.sql("RANDOM()")).limit(count) }

  # Première photo de chaque album (ordre de l'album), en une requête : la couverture des cartes.
  def self.album_covers(albums)
    ranked = where(gallery_album_id: albums.map(&:id))
             .select("gallery_photos.*, ROW_NUMBER() OVER (PARTITION BY gallery_album_id ORDER BY position, created_at) AS album_rank")
    from(ranked, :gallery_photos).where(album_rank: 1)
  end
  scope :without_album, -> { where(gallery_album_id: nil) }
  # Galerie publique : photos hors album ou dans un album publié (un brouillon ne publie rien).
  scope :publicly_visible, -> { without_album.or(where(gallery_album_id: GalleryAlbum.published.select(:id))) }

  # Envoi groupé depuis l'admin : chaque fichier devient une photo ; renvoie [enregistrées, refusées].
  def self.upload_many(images:, album:, uploaded_by:)
    # flatten + compact_blank : le champ caché vide de file_field multiple ne doit jamais devenir une photo.
    photos = Array(images).flatten.compact_blank.map { |image| new(image: image, gallery_album: album, created_by_user: uploaded_by) }
    photos.partition(&:save)
  end

  # Toujours servi en WebP (mieux compressé que JPEG/PNG à qualité égale) quel
  # que soit le format d'origine — chargement rapide garanti côté public.
  def thumb
    image.variant(resize_to_fill: [ 400, 400 ], format: :webp, saver: { quality: 75 })
  end

  # Texte alternatif : légende, sinon titre de l'album.
  def alt_text
    caption || gallery_album&.title
  end

  def full
    image.variant(resize_to_limit: [ 1600, 1600 ], format: :webp, saver: { quality: 82 })
  end

  # Moves the uploaded file to the HD archive and replaces the served image with a web
  # master (WebP, max WEB_MASTER_SIZE px, EXIF/XMP/IPTC removed: no GPS location published;
  # the ICC colour profile is kept so wide-gamut phone photos keep their colours).
  # GIFs are left untouched to keep animations.
  # Both files are stored before the photo points to them: a failed upload changes nothing,
  # so the job can retry and the uploaded file stays in place.
  def archive_original!
    source = image.blob
    return if original.attached? || source.content_type == "image/gif"

    stored = []
    source.open do |file|
      store_blob(stored, file, source.filename.to_s, source.content_type, service_name: "archive")
      store_blob(stored, web_master(file), "#{source.filename.base}.webp", "image/webp")
    end
    update!(original: stored.first, image: stored.last)
  rescue StandardError
    GalleryPhotos::DiscardBlobsJob.perform_later(stored.map(&:id)) if stored.present?
    raise
  end

  private

  # Records the blob before its upload, so that a failed upload can be cleaned up too.
  def store_blob(stored, io, filename, content_type, service_name: nil)
    io.rewind
    blob = ActiveStorage::Blob.create_before_direct_upload!(
      filename: filename, byte_size: io.size, checksum: OpenSSL::Digest::MD5.file(io.path).base64digest,
      content_type: content_type, service_name: service_name, metadata: { identified: true }
    )
    stored << blob
    blob.upload_without_unfurling(io)
  end

  def web_master(file)
    ImageProcessing::Vips.source(file.path)
                         .resize_to_limit(WEB_MASTER_SIZE, WEB_MASTER_SIZE)
                         .convert("webp")
                         .saver(quality: 85, keep: :icc)
                         .call
  end

  def validate_image
    validate_image_attachment(image)
  end

  def set_position
    self.position ||= self.class.maximum(:position).to_i + 1
  end
end
