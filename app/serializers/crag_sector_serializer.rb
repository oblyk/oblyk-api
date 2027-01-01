# frozen_string_literal: true

class CragSectorSerializer < BaseSerializer
  belongs_to :crag
  belongs_to :user

  attributes :id,
             :crag_id,
             :name,
             :app_path,
             :crag_app_path,
             :slug_name,
             :description,
             :rain,
             :sun,
             :latitude,
             :longitude,
             :elevation,
             :north,
             :north_east,
             :east,
             :south_east,
             :south,
             :south_west,
             :west,
             :north_west,
             :orientations,
             :ascents_count,
             :ascent_users_count

  attribute :routes_figures do |object|
    {
      count: object.crag_routes_count,
      grade: {
        min_value: object.min_grade_value,
        max_value: object.max_grade_value,
        max_text: object.max_grade_text,
        min_text: object.min_grade_text
      }
    }
  end

  attribute :photo, if: proc { |_object, params| params[:with_photo] == true } do |object|
    {
      id: object.photo&.id,
      attachments: {
        picture: object.attachment_object(object.photo&.picture, "CragSector_picture")
      }
    }
  end

  attribute :versions_count, if: proc { |_object, params| with_details?(params, :CragSector) } do |object|
    object.versions.count
  end

  attribute :photo_count, if: proc { |_object, params| with_details?(params, :CragSector) } do |object|
    object.photos.count
  end

  attribute :history, if: proc { |_object, params| with_details?(params, :CragSector) } do |object|
    {
      created_at: object.created_at,
      updated_at: object.updated_at
    }
  end
end
