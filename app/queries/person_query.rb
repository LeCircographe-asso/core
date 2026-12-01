# frozen_string_literal: true

module PersonQuery
  def self.with_user_account
    Person.joins(:user)
  end

  def self.without_user_account
    Person.where.missing(:user)
  end

  def self.search_by_contact(search_term)
    return Person.none if search_term.blank?

    Person.where(
      "first_name ILIKE ? OR last_name ILIKE ? OR email ILIKE ? OR phone ILIKE ?",
      "%#{search_term}%", "%#{search_term}%", "%#{search_term}%", "%#{search_term}%"
    )
  end

  def self.main_people
    Person.where(deleted_at: nil)
  end

  def self.active
    Person.where(deleted_at: nil)
  end
end
