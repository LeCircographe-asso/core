# frozen_string_literal: true

require "rails_helper"

RSpec.describe PaginationHelper do
  def series(page, last) = helper.pagination_series(Struct.new(:page, :last).new(page, last))

  it "lists every page when there are few" do
    expect(series(2, 4)).to eq([ 1, "2", 3, 4 ])
  end

  it "keeps the first and last pages and marks the skipped ones" do
    expect(series(6, 20)).to eq([ 1, :gap, 4, 5, "6", 7, 8, :gap, 20 ])
  end

  it "does not mark a gap next to the first or last page" do
    expect(series(1, 20)).to eq([ "1", 2, 3, :gap, 20 ])
    expect(series(18, 20)).to eq([ 1, :gap, 16, 17, "18", 19, 20 ])
  end

  it "has no current page past the last one" do
    expect(series(9, 3)).to eq([ 1, 2, 3 ])
  end
end
