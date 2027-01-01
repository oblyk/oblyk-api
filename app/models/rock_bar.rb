# frozen_string_literal: true

class RockBar < ApplicationRecord
  belongs_to :crag, optional: true
  belongs_to :user, optional: true
  belongs_to :crag_sector, optional: true

  validates :polyline, presence: true

  def app_path
    "/crags/#{crag_id}/#{crag.slug_name}/maps"
  end

  def to_geo_json
    {
      type: "Feature",
      properties: {
        type: "RockBar",
        id: id,
        crag_id: crag_id,
        sector_id: crag_sector_id,
        icon: nil
      },
      geometry: { type: "LineString", coordinates: revers_lat_lng }
    }
  end

  private

  def revers_lat_lng
    polyline.map do |coordinates|
      [ coordinates[1], coordinates[0] ]
    end
  end
end
