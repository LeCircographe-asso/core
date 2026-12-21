# frozen_string_literal: true

require "rails_helper"

# The printed lines on a white page, turned and shifted like a scan, with ink around the places of the words.
RSpec.describe Intake::PrintedForm do
  def page(turn: 0, shift: 0)
    sheet = Vips::Image.black(884, 1250).invert
    described_class::LINES.each do |name, (x, y)|
      line = Vips::Image.new_from_file(Rails.root.join("app/services/intake/printed_lines/#{name}.png").to_s).extract_band(0)
      sheet = sheet.insert(line, x, y)
    end
    sheet = sheet.mutate { |image| yield image } if block_given?
    sheet.similarity(angle: turn, background: 255).crop(0, 0, 884, 1250).wrap(x: shift, y: shift).resize(1.871).cast(:uchar).write_to_buffer(".png")
  end

  def word(field, answer) = described_class::CHOICES.fetch(field).fetch(answer)

  def stroke(image, left, right, height) = image.draw_rect!([ 0 ], left, height, right - left, 2, fill: true)

  def ring(image, (left, right, top, bottom))
    stroke(image, left - 5, right + 5, top - 6)
    stroke(image, left - 5, right + 5, bottom + 5)
  end

  def read(...) = described_class.new(page(...)).read

  it "finds nothing on an empty form, instead of guessing" do
    expect(read).to have_attributes(doubtful: [], answers: {
      "occupation" => nil, "image_rights" => nil, "payment_amount" => nil, "payment_method" => nil, "newsletter" => "non", "get_involved" => "non"
    })
  end

  it "reads what is ringed, underlined or ticked, on a page shifted and askew" do
    reading = read(turn: 0.8, shift: 9) do |image|
      ring(image, word("occupation", "Intermittent.e du spectacle"))
      ring(image, word("payment_amount", "7"))
      left, right, _top, bottom = word("payment_method", "CB")
      stroke(image, left, right, bottom + 5)
      left, right, top, bottom = described_class::BOXES["newsletter"]
      image.draw_line!([ 0 ], left + 2, top + 2, right - 2, bottom - 2)
      image.draw_line!([ 0 ], left + 3, top + 2, right - 1, bottom - 2)
    end

    expect(reading.answers).to eq("occupation" => "Intermittent.e du spectacle", "image_rights" => nil, "payment_amount" => "7", "payment_method" => "CB",
                                  "newsletter" => "oui", "get_involved" => "non")
  end

  it "reads why the rate is reduced, and leaves two reasons to a person" do
    tick = ->(image, reason) { left, right, top, bottom = described_class::REASONS[reason]; image.draw_rect!([ 0 ], left + 6, top + 6, right - left - 12, bottom - top - 12, fill: true) }

    expect(read { |image| tick.call(image, "RSA") }.answers["reduced_rate_reason"]).to eq("RSA")
    both = read { |image| %w[RSA Étudiant].each { |reason| tick.call(image, reason) } }
    expect(both).to have_attributes(doubtful: %w[reduced_rate_reason], answers: hash_excluding("reduced_rate_reason"))
    expect(described_class::REASONS.keys - Person::REDUCED_RATE_REASONS).to be_empty
  end

  it "cuts the handwriting out of the larger drawing" do
    image = page(turn: 0.8, shift: 9)
    larger = Vips::Image.new_from_buffer(image, "").resize(2).write_to_buffer(".png")
    cut = Vips::Image.new_from_buffer(described_class.new(image).handwriting(larger), "")

    expect(cut.width).to be_between(2600, 2800)
    expect(cut.height).to be_between(1300, 1500)
    expect(described_class.new(Vips::Image.black(884, 1250).invert.write_to_buffer(".png")).handwriting(larger)).to be_nil
  end

  it "points at a trace in a box instead of deciding alone" do
    reading = read { |image| image.draw_rect!([ 0 ], 154, 733, 1, 2, fill: true) }

    expect(reading.doubtful).to eq(%w[newsletter])
  end

  it "takes the other answer when one of two is crossed out" do
    expect(read { |image| stroke(image, 582, 618, 580) }.answers["image_rights"]).to eq("oui")
  end

  it "leaves two ringed answers to a person" do
    reading = read { |image| described_class::CHOICES["image_rights"].each_value { |place| ring(image, place) } }

    expect(reading.answers["image_rights"]).to be_nil
    expect(reading.doubtful).to eq(%w[image_rights])
  end

  it "proposes a small mark on one word alone, for a person to confirm" do
    reading = read do |image|
      left, right, _top, bottom = word("payment_method", "Espèces")
      stroke(image, left, left + ((right - left) / 3), bottom + 5)
    end

    expect(reading.answers["payment_method"]).to eq("Espèces")
    expect(reading.doubtful).to eq(%w[payment_method])
  end

  it "does not recognize another sheet" do
    expect(described_class.new(Vips::Image.black(884, 1250).invert.write_to_buffer(".png")).read).to be_nil
  end
end
