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

  describe 'deletion' do
    it 'removes the links to its tags but keeps the tags, and the other way round' do
      tag = Tag.create!(name: 'Trapèze')
      blog.tags << tag
      expect { blog.destroy! }.to change(TagBlog, :count).by(-1).and(not_change(Tag, :count))

      kept = create(:blog, tags: [ tag ])
      tag.destroy!
      expect(kept.reload.tags).to be_empty
    end
  end

  describe 'cover image' do
    it 'accepts an image and refuses anything else' do
      blog.cover_image.attach(io: Rails.public_path.join('icon.png').open, filename: 'icon.png')
      expect(blog).to be_valid

      blog.cover_image.attach(io: StringIO.new('texte'), filename: 'notes.txt', content_type: 'text/plain')
      expect(blog).not_to be_valid
      expect(blog.errors[:cover_image]).to be_present
    end
  end

  describe 'creation' do
    it 'can be created with title' do
      expect(blog).to be_persisted
      expect(blog.title).to be_present
    end
  end
end
