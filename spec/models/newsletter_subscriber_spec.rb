# frozen_string_literal: true

require 'rails_helper'

RSpec.describe NewsletterSubscriber, type: :model do
  describe 'validations' do
    it 'can be created' do
      subscriber = NewsletterSubscriber.new(
        email: 'test@example.com',
        subscribed: true,
        source: 'web'
      )
      expect(subscriber).to be_present
    end

    it 'requires email' do
      subscriber = NewsletterSubscriber.new(subscribed: true, source: 'web')
      expect(subscriber).not_to be_valid
      expect(subscriber.errors[:email]).to include(I18n.t('errors.messages.blank'))
    end

    it 'requires valid email format' do
      subscriber = NewsletterSubscriber.new(email: 'invalid-email', subscribed: true, source: 'web')
      expect(subscriber).not_to be_valid
      expect(subscriber.errors[:email]).to be_present
    end

    it 'requires unique email' do
      create(:newsletter_subscriber, email: 'test@example.com')

      duplicate = NewsletterSubscriber.new(email: 'test@example.com', subscribed: true, source: 'web')
      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:email]).to include(I18n.t('errors.messages.taken'))
    end

    it 'defaults to subscribed' do
      subscriber = create(:newsletter_subscriber)
      expect(subscriber.subscribed).to be true
    end
  end

  describe 'associations' do
    it 'belongs to person (optional)' do
      person = create(:person)
      subscriber = create(:newsletter_subscriber, person: person)
      expect(subscriber.person).to eq(person)
    end

    it 'can exist without person' do
      subscriber = create(:newsletter_subscriber, :orphaned)
      expect(subscriber.person).to be_nil
    end
  end

  describe 'scopes' do
    let!(:subscribed_subscriber) { create(:newsletter_subscriber, :subscribed) }
    let!(:unsubscribed_subscriber) { create(:newsletter_subscriber, :unsubscribed) }

    it 'finds subscribed subscribers' do
      expect(NewsletterSubscriber.subscribed).to include(subscribed_subscriber)
      expect(NewsletterSubscriber.subscribed).not_to include(unsubscribed_subscriber)
    end

    it 'finds unsubscribed subscribers' do
      expect(NewsletterSubscriber.unsubscribed).to include(unsubscribed_subscriber)
      expect(NewsletterSubscriber.unsubscribed).not_to include(subscribed_subscriber)
    end
  end

  describe 'callbacks' do
    it 'generates unsubscribe_token before create' do
      subscriber = NewsletterSubscriber.new(email: 'test@example.com', subscribed: true, source: 'web')
      expect(subscriber.unsubscribe_token).to be_nil

      subscriber.save!

      expect(subscriber.unsubscribe_token).to be_present
    end

    it 'sets subscribed_at before create' do
      subscriber = NewsletterSubscriber.new(email: 'test@example.com', subscribed: true, source: 'web')
      expect(subscriber.subscribed_at).to be_nil

      subscriber.save!

      expect(subscriber.subscribed_at).to be_present
    end

    it 'normalizes email before validation' do
      subscriber = NewsletterSubscriber.new(email: '  TEST@EXAMPLE.COM  ', subscribed: true, source: 'web')
      subscriber.valid?

      expect(subscriber.email).to eq('test@example.com')
    end
  end

  describe '#unsubscribe!' do
    it 'marks subscriber as unsubscribed' do
      subscriber = create(:newsletter_subscriber, :subscribed)

      subscriber.unsubscribe!

      expect(subscriber.subscribed).to be false
      expect(subscriber.unsubscribed_at).to be_present
    end
  end

  describe '#resubscribe!' do
    it 'marks subscriber as subscribed' do
      subscriber = create(:newsletter_subscriber, :unsubscribed)

      subscriber.resubscribe!

      expect(subscriber.subscribed).to be true
      expect(subscriber.subscribed_at).to be_present
      expect(subscriber.unsubscribed_at).to be_nil
    end
  end
end
