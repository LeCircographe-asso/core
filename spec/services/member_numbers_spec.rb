# frozen_string_literal: true

require 'rails_helper'

RSpec.describe MemberNumbers do
  describe '.generate' do
    it 'generates member number in correct format' do
      number = described_class.generate('U')
      expect(number).to match(/^\d{2}U\d{3}$/)
    end

    it 'generates member number with current year' do
      current_year = Date.current.year.to_s.last(2)
      number = described_class.generate('U')
      expect(number).to start_with(current_year)
    end

    it "generates 'U' type for basic membership" do
      number = described_class.generate('BASIQUE')
      expect(number).to match(/^\d{2}U\d{3}$/)
    end

    it "generates 'C' type for circus membership" do
      # Create a person with a circus member number to ensure correct generation
      create(:person, member_number: '25C001')

      number = described_class.generate('CIRQUE')
      expect(number).to match(/^\d{2}C\d{3}$/)
    end

    it 'generates sequential numbers' do
      # Create a person with a member number to ensure sequential generation
      create(:person, member_number: '25U001')

      number1 = described_class.generate('U')
      # Create Person with number1 to force next generation to be sequential
      create(:person, member_number: number1)
      number2 = described_class.generate('U')

      expect(number1).not_to eq(number2)

      # Extract numbers from format YYTNNN
      num1 = number1.gsub(/^\d{2}U/, '').to_i
      num2 = number2.gsub(/^\d{2}U/, '').to_i

      # The second number should be greater than the first
      expect(num2).to be > num1
    end

    it 'avoids conflicts with existing numbers' do
      # Create a person with a specific number
      create(:person, member_number: '25U001')

      # Generate new number - should not conflict with existing
      number = described_class.generate('U')

      expect(number).not_to eq('25U001')
      # Verify uniqueness
      expect(Person.exists?(member_number: number)).to be false
      expect(MemberNumberHistory.exists?(member_number: number)).to be false
    end

    it 'handles different membership types separately' do
      number_u = described_class.generate('U')
      number_c = described_class.generate('C')

      expect(number_u).to match(/^\d{2}U\d{3}$/)
      expect(number_c).to match(/^\d{2}C\d{3}$/)
    end
  end

  describe '.assign' do
    let(:person) { create(:person) }

    it 'assigns member number to person' do
      result = described_class.assign(person)

      expect(result).to be_present
      expect(person.reload.member_number).to eq(result)
      expect(result).to match(/^\d{2}[UC]\d{3}$/)
    end

    it 'returns existing member number if already assigned' do
      person.update!(member_number: '25U001', skip_membership_validation: true)

      result = described_class.assign(person)

      expect(result).to eq('25U001')
    end

    it 'determines membership type from active membership' do
      membership_type = create(:membership_type, category: :circus)
      create(:membership, person: person, membership_type: membership_type, status: :active)

      result = described_class.assign(person)

      expect(result).to match(/^\d{2}C\d{3}$/)
    end

    it 'uses basic type for basic membership' do
      membership_type = create(:membership_type, category: :basic)
      create(:membership, person: person, membership_type: membership_type, status: :active)

      result = described_class.assign(person)

      expect(result).to match(/^\d{2}U\d{3}$/)
    end

    it "uses 'U' as default when no active membership" do
      result = described_class.assign(person)

      expect(result).to match(/^\d{2}U\d{3}$/)
    end

    it 'creates member number history' do
      expect do
        described_class.assign(person)
      end.to change(person.member_number_histories, :count).by(1)

      history = person.member_number_histories.first
      expect(history.member_number).to eq(person.member_number)
      expect(history.membership_type).to eq('Basique')
      expect(history.year).to eq(Date.current.year)
      expect(history.notes).to eq("Numéro d'adhérent initial")
    end

    it 'uses the year of the membership when it did not start this year' do
      last_year = Date.current.year - 1

      number = described_class.assign(person, 'U', year: last_year)

      expect(number).to start_with("#{last_year.to_s.last(2)}U")
      expect(person.member_number_histories.sole.year).to eq(last_year)
    end

    it 'skips membership validation during assignment' do
      # Remove any existing memberships
      person.memberships.destroy_all

      expect do
        described_class.assign(person)
      end.not_to raise_error

      expect(person.reload.member_number).to be_present
    end
  end

  describe '.parse' do
    it 'parses valid member number' do
      result = described_class.parse('25U001')

      expect(result).to eq({
                             year: '2025',
                             type: 'Basique',
                             number: 1,
                             full_year: '25',
                             type_code: 'U'
                           })
    end

    it 'parses circus member number' do
      result = described_class.parse('25C001')

      expect(result).to eq({
                             year: '2025',
                             type: 'Cirque',
                             number: 1,
                             full_year: '25',
                             type_code: 'C'
                           })
    end

    it 'returns nil for invalid format' do
      result = described_class.parse('invalid')
      expect(result).to be_nil
    end

    it 'returns nil for nil input' do
      result = described_class.parse(nil)
      expect(result).to be_nil
    end

    it 'returns nil for empty string' do
      result = described_class.parse('')
      expect(result).to be_nil
    end
  end

  describe '.valid_format?' do
    it 'validates correct format' do
      expect(described_class.valid_format?('25U001')).to be true
      expect(described_class.valid_format?('25C999')).to be true
      expect(described_class.valid_format?('25U1234')).to be true # 4 digits
      expect(described_class.valid_format?('25U12345')).to be true # 5 digits
    end

    it 'rejects invalid format' do
      expect(described_class.valid_format?('25X001')).to be false # Wrong type code
      expect(described_class.valid_format?('25U01')).to be false # Too short
      expect(described_class.valid_format?('25U123456')).to be false # Too long
      expect(described_class.valid_format?('invalid')).to be false
      expect(described_class.valid_format?(nil)).to be false
      expect(described_class.valid_format?('')).to be false
    end
  end
end
