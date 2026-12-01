# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Roleable do
  describe '#can?' do
    it 'lets only admin and super_admin offer items' do
      expect(create(:user, :admin).can?("items.offer")).to be(true)
      expect(create(:user, :super_admin).can?("items.offer")).to be(true)
      expect(create(:user, :volunteer).can?("items.offer")).to be(false)
      expect(create(:user, system_role: :web_visitor).can?("items.offer")).to be(false)
    end
  end
end
