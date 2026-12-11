# frozen_string_literal: true

module Embedded
  class SprayWallSerializer < BaseSerializer
    include AttachmentsSerializerHelper

    belongs_to :gym, serializer: Embedded::SprayWallGymSerializer
    belongs_to :gym_sector, serializer: Embedded::GymSectorSerializer, optional: true
    has_many :spray_wall_holds, serializer: Embedded::SprayWallHoldSerializer, lazy_load_data: true

    attributes :id,
               :name,
               :title,
               :number,
               :opened_at,
               :gym_id,
               :gym_sector_id,
               :picture_height,
               :picture_width,
               :archived_at,
               :app_path,
               :spray_wall_holds_count,
               :spray_wall_routes_count,
               :spray_wall_users_count

    def self.picture_attachment(object)
      object.attachment_object(object.picture)
    end

    def self.avatar_attachment(object)
      picture_attachment(object)
    end
  end
end
