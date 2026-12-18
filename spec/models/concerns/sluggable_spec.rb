# frozen_string_literal: true

require "rails_helper"

RSpec.describe Sluggable do
  it "gives an event a readable address from its name, unique and fixed at creation" do
    first = create(:event, name: "Gala de Noël")
    second = create(:event, name: "Gala de Noël")

    expect([ first.slug, second.slug ]).to eq(%w[gala-de-noel gala-de-noel-2])
    expect(first.to_param).to eq("gala-de-noel")

    first.update!(name: "Gala d'hiver")
    expect(first.reload.slug).to eq("gala-de-noel")
  end

  it "gives an article a readable address from its title" do
    expect(create(:blog, title: "Rentrée 2027 !").slug).to eq("rentree-2027")
  end

  it "finds a record by its address or by its old number" do
    event = create(:event, name: "Atelier trapèze")

    expect(Event.find_by_param!("atelier-trapeze")).to eq(event)
    expect(Event.find_by_param!(event.id.to_s)).to eq(event)
    expect { Event.find_by_param!("inconnu") }.to raise_error(ActiveRecord::RecordNotFound)
    expect { Event.find_by_param!("#{event.id}-atelier") }.to raise_error(ActiveRecord::RecordNotFound)
  end
end
