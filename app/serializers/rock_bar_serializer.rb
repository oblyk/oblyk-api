# frozen_string_literal: true

class RockBarSerializer < BaseSerializer
  belongs_to :crag
  belongs_to :crag_sector

  attributes :id,
             :app_path,
             :polyline,
             :crag_sector_id

  attribute :history do |object|
    {
      created_at: object.created_at,
      updated_at: object.updated_at
    }
  end
end
