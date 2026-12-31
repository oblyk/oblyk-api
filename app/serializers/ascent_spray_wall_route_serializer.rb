# frozen_string_literal: true

class AscentSprayWallRouteSerializer < BaseSerializer
  belongs_to :user
  belongs_to :gym
  belongs_to :spray_wall_route

  attributes :id,
             :type,
             :ascent_status,
             :user_id,
             :spray_wall_route_id,
             :comments_count,
             :max_grade_value,
             :min_grade_value,
             :max_grade_text,
             :min_grade_text,
             :released_at,
             :private_comment,
             :hardness_status,
             :gym_grade_level,
             :gym_grade_level_length,
             :gym_grade_level_color,
             :gym_grade_sub_level,
             :gym_grade_sub_level_max,
             :gym_id,
             :color_system_line_id

  attribute :ascent_comment do |object|
    if object.ascent_comment.present?
      {
        id: object.ascent_comment.id,
        body: object.ascent_comment.body
      }
    end
  end

  # Private note of the author unless `private_comment` is explicitly false, their public comment is `ascent_comment`
  attribute :comment do |object, params|
    object.comment if object.private_comment == false || (params[:current_user] && params[:current_user].id == object.user_id)
  end

  attribute :history do |object|
    {
      created_at: object.created_at,
      updated_at: object.updated_at
    }
  end
end
