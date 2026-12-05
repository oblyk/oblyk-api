# frozen_string_literal: true

class SprayWallRouteSerializer < BaseSerializer
  belongs_to :spray_wall
  belongs_to :user
  belongs_to :spray_wall_route_parent, serializer: SprayWallRouteSerializer, record_type: :spray_wall_route
  has_many :spray_wall_route_holds, lazy_load_data: true
  has_many :my_ascents,
           serializer: AscentSprayWallRouteSerializer,
           record_type: :ascent_spray_wall_route,
           lazy_load_data: true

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
             :spray_wall_route_parent_id,
             :spray_wall_holds_count,
             :inactive_holds_count,
             :ascents_count,
             :comments_count,
             :all_comments_count,
             :spray_wall_route_variants_count,
             :likes_count,
             :videos_count,
             :created_at,
             :updated_at

  attribute :grade_to_s, &:grade_text

  attribute :current_user do |object, params|
    is_author = params[:current_user]&.id == object.user_id
    # params[:route_ids_with_other_users_ascents] and params[:route_ids_with_other_users_sent_ascents]
    # are preloaded by index to avoid queries per route
    other_users_ascents = if params.key?(:route_ids_with_other_users_ascents)
                            params[:route_ids_with_other_users_ascents].include?(object.id)
                          else
                            is_author && object.other_users_ascents?
                          end
    other_users_sent_ascents = if params.key?(:route_ids_with_other_users_sent_ascents)
                                 params[:route_ids_with_other_users_sent_ascents].include?(object.id)
                               else
                                 is_author && object.other_users_sent_ascents?
                               end
    {
      is_author: is_author,
      can_be_edit: is_author && !other_users_sent_ascents, # full edit, holds included
      can_edit_details: is_author, # name, comment, styles, grade
      can_be_destroy: is_author && !other_users_ascents
    }
  end
end
