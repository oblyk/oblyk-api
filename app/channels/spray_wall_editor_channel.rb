# frozen_string_literal: true

class SprayWallEditorChannel < ApplicationCable::Channel
  def subscribed
    stop_all_streams
    spray_wall = SprayWall.find_by id: params[:spray_wall_id]
    return reject unless spray_wall&.gym&.administered_by?(current_user)

    stream_for spray_wall
  end

  def unsubscribed
    stop_all_streams
  end
end
