# frozen_string_literal: true

class PhotoSerializer < BaseSerializer
  include AttachmentsSerializerHelper

  belongs_to :user

  attributes :id,
             :description,
             :exif_model,
             :exif_make,
             :source,
             :alt,
             :copyright_by,
             :copyright_nc,
             :copyright_nd,
             :photo_height,
             :photo_width,
             :likes_count,
             :illustrable_type,
             :illustrable_id,
             :copy,
             :app_path

  # Attribute and not a relationship: crag -> photo -> illustrable -> crag would be a loop once deserialized
  attribute :illustrable, if: proc { |_object, params| params[:with_illustrable] == true } do |object|
    illustrable = object.illustrable
    if illustrable
      json = {
        type: object.illustrable_type,
        id: illustrable.id,
        name: illustrable.rich_name,
        slug_name: illustrable.slug_name,
        app_path: illustrable.app_path,
        location: illustrable.location
      }
      if %w[CragSector CragRoute].include?(object.illustrable_type)
        json[:crag] = {
          id: illustrable.crag.id,
          name: illustrable.crag.name,
          slug_name: illustrable.crag.slug_name,
          app_path: illustrable.crag.app_path
        }
      end
      json
    end
  end

  attribute :history do |object|
    {
      created_at: object.created_at,
      updated_at: object.updated_at
    }
  end

  def self.picture_attachment(object)
    object.attachment_object(object.picture, "#{object.illustrable_type}_picture")
  end
end
