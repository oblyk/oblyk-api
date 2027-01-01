# frozen_string_literal: true

class PlaceOfSale < ApplicationRecord
  include StripTagable
  include WebUrlValidatable
  include Geolocable

  belongs_to :user, optional: true
  belongs_to :guide_book_paper
  has_many :reports, as: :reportable

  validates :name, presence: true
  validates_web_url :url

  def app_path
    "/guide-book-papers/#{guide_book_paper.id}/#{guide_book_paper.slug_name}/points-of-sale"
  end

  def location
    [ latitude, longitude ]
  end

  def to_geo_json(minimalistic: false)
    features = {
      type: "Feature",
      properties: {
        type: "PlaceOfSale",
        id: id,
        guide_book_paper_id: guide_book_paper_id,
        icon: "place-of-sale-marker"
      },
      geometry: { type: "Point", coordinates: [ Float(longitude), Float(latitude), 0.0 ] }
    }
    unless minimalistic
      features[:properties].merge!(
        {
          name: name,
          description: description,
          url: url,
          localization: "#{address} #{code_country} #{city} (#{country}) "
        }
      )
    end
    features
  end
end
