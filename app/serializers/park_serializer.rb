# frozen_string_literal: true

class ParkSerializer < BaseSerializer
  include AttachmentsSerializerHelper

  belongs_to :crag
  belongs_to :user

  attributes :id,
             :app_path,
             :description,
             :latitude,
             :longitude,
             :elevation

  attribute :history do |object|
    {
      created_at: object.created_at,
      updated_at: object.updated_at
    }
  end

  def self.static_map_attachment(object)
    object.attachment_object(object.static_map)
  end
end
