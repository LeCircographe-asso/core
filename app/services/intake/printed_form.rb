# frozen_string_literal: true

require "vips"

module Intake
  # What is ringed, underlined, crossed out or ticked on the printed form of 2026. The vision models cannot tell
  # that nothing is ringed: they pick an answer. This looks for the ink instead. The printed lines give the place
  # of the page in the scan, hence of each printed word, and a ring leaves dark pixels above and below its word.
  class PrintedForm
    # All places are measured on a page 884 pixels wide.
    LAYOUT_WIDTH = 884
    LINES = {
      "activities" => [ 128, 214 ], "prices" => [ 128, 234 ], "image_rights" => [ 125, 572 ], "consent" => [ 125, 609 ],
      "project" => [ 125, 699 ], "newsletter" => [ 172, 725 ], "involved" => [ 172, 755 ], "reduced" => [ 125, 866 ]
    }.freeze
    # Choices: { answer => [left, right, top, bottom] of the printed word }.
    CHOICES = {
      "occupation" => {
        "Étudiant.e" => [ 210, 277, 465, 479 ], "Intermittent.e du spectacle" => [ 291, 468, 465, 479 ], "Employé.e" => [ 482, 548, 465, 479 ],
        "Artisan" => [ 563, 608, 465, 479 ], "Cadre" => [ 623, 660, 465, 479 ], "Fonctionnaire" => [ 129, 219, 496, 509 ],
        "Libérale" => [ 234, 285, 496, 509 ], "Sans emploi" => [ 300, 387, 496, 509 ], "Retraité.e" => [ 393, 455, 496, 509 ]
      },
      "image_rights" => { "oui" => [ 539, 565, 575, 587 ], "non" => [ 585, 615, 575, 587 ] },
      "payment_amount" => { "7" => [ 231, 248, 826, 839 ], "10" => [ 272, 296, 826, 839 ] },
      "payment_method" => {
        "Espèces" => [ 353, 406, 826, 839 ], "CB" => [ 434, 451, 826, 839 ], "Chèque" => [ 479, 526, 826, 839 ], "Autre" => [ 547, 583, 826, 839 ]
      }
    }.freeze
    # Boxes to tick: an empty one is a "non".
    BOXES = { "newsletter" => [ 144, 166, 723, 747 ], "get_involved" => [ 144, 166, 753, 777 ] }.freeze

    PIECE = 110          # the lines are looked for in short pieces, which stay alike when the page is askew
    # Why the rate is reduced, in the words of Person::REDUCED_RATE_REASONS.
    REASONS = {
      "Mineur" => [ 143, 165, 891, 914 ], "RSA" => [ 254, 277, 891, 914 ], "Situation Handicap" => [ 342, 364, 891, 914 ], "Étudiant" => [ 527, 549, 891, 914 ]
    }.freeze
    # Where people write by hand: the frame of the number, then from the name to the discipline.
    NUMBER_FRAME = [ 520, 712, 104, 162 ].freeze
    IDENTITY = [ 122, 830, 256, 548 ].freeze
    SEARCH = 48          # how far from its place a piece is looked for
    LIKENESS = 0.5       # correlation above which it is the same text
    MAX_GAP = 3.0        # distance allowed between a piece and the place given by the others
    MIN_PIECES = 8
    DARK = 0.68          # share of the brightness of the paper
    REACH = 13           # a ring or a line under the word stays this close to it
    MARKED = 0.8         # share of the width of a word covered by ink, above plus below (2 for a perfect ring)
    FAINT = 0.15         # a small mark on one word alone: proposed, for a person to confirm
    ALONE = 0.4          # the other words of the line have at most this share of the ink of the marked one
    BELOW = 0.4
    CROSSED = 0.93       # a line of pixels this dark from one end of the word to the other crosses it out
    TICKED = 0.012       # share of ink in a box: none in an empty one, 0.026 for the faintest tick seen
    TRACE = (0.004..0.02) # a speck or a faint tick: for a person to look at

    Reading = Struct.new(:answers, :doubtful, keyword_init: true)

    # `image`: the bytes of the page.
    def initialize(image)
      page = Vips::Image.new_from_buffer(image, "").colourspace(:b_w).extract_band(0)
      @page = page.copy_memory
      @small = page.resize(LAYOUT_WIDTH.fdiv(page.width)).cast(:uchar).copy_memory
    end

    # nil when the printed lines are not there: another form, or a sheet written by hand.
    def read
      return unless place

      answers = {}
      doubtful = []
      CHOICES.each do |field, words|
        answers[field], sure = choose(words)
        doubtful << field unless sure
      end
      BOXES.each do |field, box|
        ink = ink_in(box)
        answers[field] = ink > TICKED ? "oui" : "non"
        doubtful << field if TRACE.cover?(ink)
      end
      reasons = reduced_rate_reasons
      answers["reduced_rate_reason"] = reasons.first if reasons.one?
      doubtful << "reduced_rate_reason" if reasons.many?
      Reading.new(answers:, doubtful:)
    end

    # The boxes ticked under "Si tarif réduit merci de préciser", nil on another sheet.
    def reduced_rate_reasons = place && REASONS.select { |_reason, box| ink_in(box) > TICKED }.keys

    # Image bytes: only the handwriting, cut out of the same page drawn larger. nil on another sheet.
    def handwriting(larger)
      return unless place

      source = Vips::Image.new_from_buffer(larger, "").colourspace(:b_w).extract_band(0)
      source.then { |image| cut(image, NUMBER_FRAME).join(cut(image, IDENTITY), :vertical, expand: true, shim: 20, background: 255) }.write_to_buffer(".png")
    end

    # How the words of a line are marked, to adjust the limits above.
    def scores(field) = CHOICES.fetch(field).transform_values { |word| [ around(word).round(2), crossed?(word) ] }

    # Share of ink in a box to tick, to adjust TICKED and TRACE.
    def box_ink(field) = ink_in(BOXES.fetch(field)).round(4)

    private

    attr_reader :page, :small

    # [answer or nil, sure?]
    def choose(words)
      crossed, others = words.partition { |_answer, word| crossed?(word) }
      marks = others.to_h { |answer, word| [ answer, around(word) ] }
      first, second = marks.sort_by { |_answer, mark| -mark }
      return [ first.first, true ] if first && first.last >= MARKED && (second.nil? || second.last <= first.last * 0.6)
      # "OUI / NON" with one of them crossed out: the other one is the answer.
      return [ others.first.first, true ] if words.size == 2 && crossed.one?
      # Seen on real forms: a tick or a small stroke instead of a ring.
      return [ first.first, false ] if first && first.last >= FAINT && (second.nil? || second.last <= first.last * ALONE)

      [ nil, first.nil? || (first.last < FAINT && crossed.empty?) ]
    end

    # Share of the columns of the word with ink just below it, plus the same just above. Ink above only is the
    # bottom of a ring around the word of the line before.
    def around(word)
      left, right, top, bottom = word
      below = columns(left, right, bottom + 2, bottom + REACH)
      below < BELOW ? below : below + columns(left, right, top - REACH, top - 2)
    end

    def columns(left, right, top, bottom)
      dark = dark_pixels(left, right, top, bottom)
      dark.transpose.count(&:any?).fdiv(dark.first.size)
    end

    def crossed?(word)
      # A tight ring also runs through the letters.
      return false if around(word) >= MARKED

      left, right, top, bottom = word
      dark = dark_pixels(left, right, top + 2, bottom - 2)
      # Two lines of pixels together, for a stroke that is not quite level.
      dark.each_cons(5).any? { |rows| rows.transpose.count(&:any?).fdiv(rows.first.size) >= CROSSED && straight?(rows) }
    end

    # A stroke has no hole; letters seen through five lines of pixels do.
    def straight?(rows) = rows.transpose.slice_when { |one, other| one.any? != other.any? }.reject { |run| run.first.any? }.all? { |run| run.size <= 1 }

    def ink_in(box)
      left, right, top, bottom = box
      dark = dark_pixels(left + 5, right - 5, top + 5, bottom - 5)
      dark.flatten.count(true).fdiv(dark.flatten.size)
    end

    def cut(image, (left, right, top, bottom))
      zoom = image.width.fdiv(LAYOUT_WIDTH)
      corners = [ left, right ].product([ top, bottom ]).map { |x, y| locate(Complex(x, y)) * zoom }
      x, far_x = corners.map(&:real).minmax.map { |value| value.round.clamp(0, image.width - 1) }
      y, far_y = corners.map(&:imaginary).minmax.map { |value| value.round.clamp(0, image.height - 1) }
      image.crop(x, y, far_x - x + 1, far_y - y + 1)
    end

    # Rows of booleans. The turn of the page is followed along the word, so that a band stays off the letters.
    def dark_pixels(left, right, top, bottom)
      zoom = page.width.fdiv(LAYOUT_WIDTH)
      width, height = [ right - left, bottom - top ].map { |size| (size * zoom).round }
      limit = paper * DARK
      Array.new(height) do |row|
        Array.new(width) do |column|
          point = locate(Complex(left + (column / zoom), top + (row / zoom))) * zoom
          x, y = point.real.round, point.imaginary.round
          x.between?(0, page.width - 1) && y.between?(0, page.height - 1) && pixels.getbyte((y * page.width) + x) < limit
        end
      end
    end

    def pixels = @pixels ||= page.cast(:uchar).write_to_memory

    def paper = @paper ||= small.percent(80)

    def locate(point) = (place.first * point) + place.last

    # [turn and scale, shift] from the layout to the scan, as complex numbers, or nil.
    def place
      return @place if defined?(@place)

      found = self.class.pieces.filter_map { |piece, corner| find(piece, corner) }
      @place = fit(found)
    end

    # Least squares, leaving out the piece furthest from its place as long as one is too far.
    def fit(found)
      while found.size >= MIN_PIECES
        from, to = found.transpose
        center, target = [ from, to ].map { |points| points.sum / points.size }
        turn = found.sum { |a, b| (a - center).conjugate * (b - target) } / from.sum { |a| (a - center).abs2 }
        shift = target - (turn * center)
        gap, worst = found.map { |a, b| [ ((turn * a) + shift - b).abs, [ a, b ] ] }.max_by(&:first)
        return [ turn, shift ] if gap <= MAX_GAP

        found -= [ worst ]
      end
    end

    # [middle of the piece in the layout, in the scan]
    def find(piece, corner)
      left, top = [ corner.real - SEARCH, 0 ].max, [ corner.imaginary - SEARCH, 0 ].max
      width, height = [ piece.width + (2 * SEARCH), small.width - left ].min, [ piece.height + (2 * SEARCH), small.height - top ].min
      return if width < piece.width || height < piece.height

      likeness, x, y = small.crop(left, top, width, height).spcor(piece).maxpos
      [ corner + Complex(piece.width / 2, piece.height / 2), Complex((left + x).to_f, (top + y).to_f) ] if likeness >= LIKENESS
    end

    # { image of a piece of printed line => its top left corner }, read once.
    def self.pieces
      @pieces ||= LINES.flat_map do |name, (x, y)|
        line = Vips::Image.new_from_file(File.join(__dir__, "printed_lines", "#{name}.png")).extract_band(0)
        (0..(line.width - PIECE)).step(PIECE).map { |left| [ line.crop(left, 0, PIECE, line.height).copy_memory, Complex(x + left, y) ] }
      end
    end
  end
end
