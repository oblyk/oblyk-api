# frozen_string_literal: true

module Api
  module Embedded
    class SprayWallsController < EmbeddedController
      before_action :set_gym

      def show
        spray_wall = @gym.spray_walls
                         .published
                         .includes(:spray_wall_holds, :gym_sector, gym: { logo_attachment: :blob }, picture_attachment: :blob)
                         .find_by(id: params[:id])

        unless spray_wall
          render json: { error: "Spray wall not found" }, status: :not_found
          return
        end

        serializer = ::Embedded::SprayWallSerializer.new(
          spray_wall,
          {
            include: %i[spray_wall_holds gym_sector gym],
            params: {
              include_attachments: {
                SprayWall: %i[picture],
                Gym: %i[logo]
              }
            }
          }
        )

        render json: serializer.serializable_hash, status: :ok
      end

      private

      def set_gym
        @gym = Gym.where.not(assigned_at: nil).find_by id: params[:gym_id]

        render json: { error: "Gym not found" }, status: :not_found unless @gym
      end
    end
  end
end
