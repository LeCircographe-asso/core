# frozen_string_literal: true

require "vips"

module Intake
  # The pages to read in a folder, one form each: the images, and every page of the PDF files.
  class Scans
    IMAGES = %w[.png .jpg .jpeg].freeze
    # An A4 page at 200 dpi: enough for handwriting, whatever the size the scanner gave the page.
    PAGE_WIDTH = 1654
    PAGE_HEIGHT = 2339

    Error = Class.new(StandardError)
    # `name` is what the sheet calls it: "a.png", or "forms.pdf p.012".
    Page = Struct.new(:name, :path, :number) do
      # Image bytes. A PDF page is drawn in memory, never written to the disk; `zoom` draws it larger.
      def read(zoom: 1)
        return path.binread unless number

        Vips::Image.thumbnail("#{path}[page=#{number - 1}]", PAGE_WIDTH * zoom, height: PAGE_HEIGHT * zoom)
                   .then { |image| image.has_alpha? ? image.flatten(background: 255) : image }.write_to_buffer(".png")
      rescue Vips::Error
        raise Error, "page #{number} cannot be drawn"
      end
    end

    # The website refuses PDF files in libvips, for what strangers upload. To call only from a local task, on
    # scans of our own: it lasts until the process ends.
    def self.allow_pdf! = Vips.block("VipsForeignLoadPdf", false)

    def initialize(dir)
      @dir = Pathname(File.expand_path(dir))
    end

    def pages = files.flat_map { |path| pages_of(path) }

    # Other kinds of files, left out.
    def unsupported = files.reject { |path| path.extname.downcase.in?([ *IMAGES, ".pdf" ]) }

    private

    attr_reader :dir

    def files
      raise ArgumentError, "#{dir} is not a folder" unless dir.directory?

      @files ||= dir.glob("**/*").select(&:file?).sort
    end

    def pages_of(path)
      name = path.relative_path_from(dir).to_s
      case path.extname.downcase
      when *IMAGES then [ Page.new(name, path) ]
      when ".pdf" then (1..page_count(path)).map { |number| Page.new(format("%s p.%03d", name, number), path, number) }
      else []
      end
    end

    def page_count(path)
      Vips::Image.pdfload(path.to_s).get("n-pages")
    rescue Vips::Error
      raise ArgumentError, "#{path.basename} cannot be opened: damaged, or protected by a password"
    end
  end
end
