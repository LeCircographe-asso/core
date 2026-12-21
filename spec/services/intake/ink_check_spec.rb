# frozen_string_literal: true

require "rails_helper"

RSpec.describe Intake::InkCheck do
  let(:dir) { Pathname(Dir.mktmpdir) }

  after { dir.rmtree }

  # The printed lines on a white page, "CB" ringed and nothing ticked: no person's writing.
  def page
    sheet = Vips::Image.black(884, 1250).invert
    Intake::PrintedForm::LINES.each do |name, (x, y)|
      sheet = sheet.insert(Vips::Image.new_from_file(Rails.root.join("app/services/intake/printed_lines/#{name}.png").to_s).extract_band(0), x, y)
    end
    left, right, top, bottom = Intake::PrintedForm::CHOICES["payment_method"]["CB"]
    sheet = sheet.mutate do |image|
      image.draw_rect!([ 0 ], left - 5, top - 6, right - left + 10, 2, fill: true)
      image.draw_rect!([ 0 ], left - 5, bottom + 5, right - left + 10, 2, fill: true)
    end
    sheet.resize(1.871).cast(:uchar).write_to_buffer(".png")
  end

  it "lists the ringed and ticked answers where the ink says something else than the person" do
    dir.join("330.png").binwrite(page)
    dir.join("331.png").binwrite("not an image of the printed form")
    forms = [
      intake_form("330", reviewed: "1", payment_method: "Espèces", payment_amount: nil, newsletter: "oui", get_involved: "Non", occupation: "Boulanger"),
      intake_form("331", reviewed: "1"), intake_form("332", reviewed: "1")
    ]
    allow(Intake::PrintedForm).to receive(:new).and_call_original
    allow(Intake::PrintedForm).to receive(:new).with("not an image of the printed form").and_return(instance_double(Intake::PrintedForm, read: nil))

    result = described_class.new(scans_dir: dir, forms:).call

    expect(result).to have_attributes(looked_at: 2, not_printed: [ "331.png" ])
    expect(result.gaps.map { |gap| [ gap.field, gap.validated, gap.read ] }).to contain_exactly([ "payment_method", "Espèces", "CB" ], [ "newsletter", "oui", "non" ])
    expect(result.gaps.first.ink["CB"].first).to be > 1
    expect(result.box_levels["get_involved"].keys).to eq([ "non" ])
  end
end
