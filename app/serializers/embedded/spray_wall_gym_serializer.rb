# frozen_string_literal: true

module Embedded
  # Light gym serializer for spray wall pages: no gym spaces / 3D elements relationships
  class SprayWallGymSerializer < BaseSerializer
    include AttachmentsSerializerHelper

    set_type :gym

    attributes :id,
               :name,
               :app_path

    def self.logo_attachment(object)
      object.attachment_object(object.logo)
    end
  end
end
