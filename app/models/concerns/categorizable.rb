# frozen_string_literal: true

# Category names come from the translations (`events.categories`, `membership_types.categories`):
# another association renames them there, the stored keys never change.
module Categorizable
  extend ActiveSupport::Concern

  def category_humanized
    self.class.category_name(category)
  end

  # Vérifications de catégorie
  def show?
    category == "show"
  end

  def workshop?
    category == "workshop"
  end

  def volunteering?
    category == "volunteering"
  end

  def other?
    category == "other"
  end

  def basic?
    category == "basic"
  end

  def circus?
    category == "circus"
  end

  class_methods do
    def category_name(category)
      I18n.t("#{model_name.plural}.categories.#{category}", default: category.to_s.humanize)
    end
  end
end
