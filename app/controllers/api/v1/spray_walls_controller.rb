# frozen_string_literal: true

module Api
  module V1
    class SprayWallsController < ApiController
      include Gymable
      include UploadVerification
      include ImageParamsConvert

      skip_before_action :protected_by_session, only: %i[index show]
      skip_before_action :protected_by_gym_administrator, only: %i[show index]
      before_action :set_spray_wall, except: %i[index create]
      before_action -> { can? GymRole::MANAGE_OPENING }, except: %i[index show]
      before_action :protected_by_subscribed_plan, only: %i[create]

      def index
        spray_wall = @gym.spray_walls.includes(picture_attachment: :blob)
        spray_wall = spray_wall.where(draft: false, archived_at: nil) if params.fetch(:active, "false") == "true"
        if params.fetch(:archived, nil)
          spray_wall = spray_wall.where.not(archived_at: nil) if params[:archived] == "true"
          spray_wall = spray_wall.where(archived_at: nil) if params[:archived] == "false"
        end

        render json: serializer(
          SprayWallSerializer,
          spray_wall,
          { params: { include_attachments: { SprayWall: %i[picture] } } }
        ), status: :ok
      end

      def show
        render json: serializer(
          SprayWallSerializer,
          @spray_wall,
          {
            include: %i[spray_wall_holds gym_sector],
            params: { include_attachments: { SprayWall: %i[picture] } }
          }
        ), status: :ok
      end

      def create
        spray_wall = SprayWall.new(spray_wall_params)
        spray_wall.gym = @gym
        if spray_wall.save
          spray_wall.set_picture_dimension!
          spray_wall = SprayWall.includes(picture_attachment: :blob).find(spray_wall.id)
          render json: serializer(
            SprayWallSerializer,
            spray_wall,
            { params: { include_attachments: { SprayWall: %i[picture] } } }
          ), status: :ok
        else
          render json: { error: spray_wall.errors }, status: :unprocessable_content
        end
      end

      def update
        if @spray_wall.update(spray_wall_params)
          @spray_wall.set_picture_dimension! if spray_wall_params.key?(:picture)
          render json: serializer(
            SprayWallSerializer,
            @spray_wall,
            { params: { include_attachments: { SprayWall: %i[picture] } } }
          ), status: :ok
        else
          render json: { error: @spray_wall.errors }, status: :unprocessable_content
        end
      end

      def destroy
        return unless @spray_wall.destroyable?

        if @spray_wall.destroy
          head :no_content
        else
          render json: { error: @spray_wall.errors }, status: :unprocessable_content
        end
      end

      def add_picture
        return unless verify_file picture_params[:picture], :image

        params[:spray_wall][:picture] = convert_image_on_params %i[spray_wall picture]
        if @spray_wall.update(picture_params)
          @spray_wall.set_picture_dimension!
          head :no_content
        else
          render json: { error: @spray_wall.errors }, status: :unprocessable_content
        end
      end

      def archived
        @spray_wall.archive!
        head :no_content
      end

      def unarchived
        @spray_wall.unarchive!
        head :no_content
      end

      def publish
        @spray_wall.publish!
        @spray_wall.opened_at = Time.current
        @spray_wall.save!
        head :no_content
      end

      def unpublish
        @spray_wall.unpublish!
        head :no_content
      end

      private

      def set_spray_wall
        @spray_wall = @gym.spray_walls.includes(picture_attachment: :blob).find params[:id]
      end

      def spray_wall_params
        params.require(:spray_wall).permit(
          :name,
          :gym_sector_id,
          :picture
        )
      end

      def picture_params
        params.require(:spray_wall).permit(
          :picture
        )
      end
    end
  end
end
