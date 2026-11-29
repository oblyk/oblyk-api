# frozen_string_literal: true

class VideoSerializer < BaseSerializer
  belongs_to :viewable, polymorphic: true
  belongs_to :user

  attributes :id,
             :url,
             :app_path,
             :description,
             :likes_count,
             :viewable_type,
             :viewable_id,
             :thumbnail_url,
             :embedded_code,
             :video_metadata,
             :video_service

  attribute :oblyk_video do |object|
    {
      path: object.video_file_path,
      content_type: object.video_content_type
    }
  end

  attribute :history do |object|
    {
      created_at: object.created_at,
      updated_at: object.updated_at
    }
  end
end
