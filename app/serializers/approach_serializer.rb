# frozen_string_literal: true

class ApproachSerializer < BaseSerializer
  belongs_to :crag
  belongs_to :user

  attributes :id,
             :app_path,
             :description,
             :approach_type,
             :polyline,
             :path_metadata,
             :length,
             :walking_time,
             :from_park

  attribute :elevation do |object|
    {
      start: object.elevation_start,
      end: object.elevation_end,
      positive_drop: object.positive_drop,
      negative_drop: object.negative_drop
    }
  end

  attribute :history do |object|
    {
      created_at: object.created_at,
      updated_at: object.updated_at
    }
  end
end
