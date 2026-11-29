# frozen_string_literal: true

class SprayWallEditorChannel < ApplicationCable::Channel
  def subscribed
    stop_all_streams
    spray_wall = SprayWall.find_by id: params[:spray_wall_id]
    return reject unless spray_wall&.gym&.administrator_has_role?(current_user, GymRole::MANAGE_OPENING)

    stream_for spray_wall
  end

  def unsubscribed
    stop_all_streams
  end
end
