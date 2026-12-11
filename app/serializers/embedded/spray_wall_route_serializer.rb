# frozen_string_literal: true

module Embedded
  class SprayWallRouteSerializer < BaseSerializer
    belongs_to :user, serializer: Embedded::UserSerializer
    has_many :spray_wall_route_holds, serializer: Embedded::SprayWallRouteHoldSerializer, lazy_load_data: true
    has_many :videos, as: :viewable, serializer: Embedded::VideoSerializer, lazy_load_data: true

    attributes :id,
               :name,
               :comment,
               :app_path,
               :styles,
               :level_index,
               :level_length,
               :level_color,
               :grade_text,
               :grade_value,
               :grade_color,
               :sub_level,
               :sub_level_max,
               :authorize_little_foot_holds,
               :authorize_volume_foot_holds,
               :circus,
               :user_id,
               :spray_wall_id,
               :spray_wall_route_parent_id,
               :spray_wall_holds_count,
               :inactive_holds_count,
               :ascents_count,
               :all_comments_count,
               :spray_wall_route_variants_count,
               :likes_count,
               :videos_count,
               :created_at,
               :updated_at

    attribute :grade_to_s, &:grade_text

    attribute :user_name do |object|
      object.user&.full_name
    end
  end
end
