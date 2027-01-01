# frozen_string_literal: true

class Country < ApplicationRecord
  include RouteFigurable

  has_many :departments
  has_many :crags, through: :departments
  has_many :crag_routes, through: :crags
  has_many :gyms, through: :departments

  def app_path
    "/escalade-en/#{slug_name}"
  end
end
