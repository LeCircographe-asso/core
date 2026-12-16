# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Blog, type: :model do
  let(:blog) { create(:blog) }

  describe 'associations' do
    it { should have_many(:tag_blogs) }
    it { should have_many(:tags).through(:tag_blogs) }
  end

  describe 'publication' do
    it 'starts as a draft' do
      expect(described_class.new).to have_attributes(draft?: true, status: 'draft')
    end

    it 'takes its date when published and keeps it when edited later' do
      draft = create(:blog, :draft, created_at: 2.months.ago)
      draft.update!(status: 'published')
      expect(draft.reload.published_at).to be_within(1.minute).of(Time.current)

      expect { draft.update!(status: 'published', title: 'Corrigé') }.not_to(change { draft.reload.published_at })
      expect { draft.update!(status: 'draft') }.to change(described_class.published, :count).by(-1)
    end
  end

  describe 'creation' do
    it 'can be created with title' do
      expect(blog).to be_persisted
      expect(blog.title).to be_present
    end
  end
end
