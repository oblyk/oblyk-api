# frozen_string_literal: true

module Api
  module V1
    class AscentSprayWallRoutesController < ApiController
      before_action :protected_by_session
      before_action :set_ascent_spray_wall_route, only: %i[show update destroy]
      before_action :protected_by_owner, only: %i[show update destroy]

      def index
        # Fetch filters
        spray_wall_route_id = params.fetch(:spray_wall_route_id, nil)
        gym_id = params.fetch(:gym_id, nil)
        ascent_status = params.fetch(:ascent_status, [])

        # Ascents base
        ascent_spray_wall_routes = @current_user.ascent_spray_wall_routes

        # Ascents in gym
        ascent_spray_wall_routes = ascent_spray_wall_routes.where(gym_id: gym_id) if gym_id

        # Ascents in gym_route
        ascent_spray_wall_routes = ascent_spray_wall_routes.where(spray_wall_route_id: spray_wall_route_id) if spray_wall_route_id

        # Filter by ascents status [project, sent, red_point, flash, onsight, repetition]
        ascent_spray_wall_routes = ascent_spray_wall_routes.where(ascent_status: ascent_status) if ascent_status.size.positive?

        render json: serializer(AscentSprayWallRouteSerializer, ascent_spray_wall_routes, { params: { current_user: @current_user } }), status: :ok
      end

      def show
        render json: serializer(AscentSprayWallRouteSerializer, @ascent_spray_wall_route, { params: { current_user: @current_user } }), status: :ok
      end

      def create
        @ascent_spray_wall_route = AscentSprayWallRoute.new(ascent_spray_wall_route_params)
        @ascent_spray_wall_route.user = @current_user

        if params[:ascent_spray_wall_route] && params[:ascent_spray_wall_route][:ascent_comment] && params[:ascent_spray_wall_route][:ascent_comment][:body].present?
          @ascent_spray_wall_route.ascent_comment = Comment.new ascent_comment_params[:ascent_comment]
          @ascent_spray_wall_route.ascent_comment.user = @current_user
        end

        if @ascent_spray_wall_route.save
          render json: spray_wall_routes_ascent_response([ @ascent_spray_wall_route.spray_wall_route_id ]), status: :created
        else
          render json: { error: @ascent_spray_wall_route.errors }, status: :unprocessable_content
        end
      end

      def update
        if params[:ascent_spray_wall_route] && params[:ascent_spray_wall_route][:ascent_comment] && params[:ascent_spray_wall_route][:ascent_comment][:body].present?
          if @ascent_spray_wall_route.ascent_comment
            @ascent_spray_wall_route.ascent_comment.body = ascent_comment_params[:ascent_comment][:body]
          else
            @ascent_spray_wall_route.ascent_comment = Comment.new(body: ascent_comment_params[:ascent_comment][:body])
            @ascent_spray_wall_route.ascent_comment.user = @current_user
          end
        elsif @ascent_spray_wall_route.ascent_comment && params[:ascent_spray_wall_route]&.key?(:ascent_comment)
          @ascent_spray_wall_route.ascent_comment = nil if @ascent_spray_wall_route.ascent_comment.destroy
        end

        if @ascent_spray_wall_route.update(ascent_spray_wall_route_params)
          @ascent_spray_wall_route.ascent_comment&.save
          render json: spray_wall_routes_ascent_response([ @ascent_spray_wall_route.spray_wall_route_id ]), status: :created
        else
          render json: { error: @ascent_spray_wall_route.errors }, status: :unprocessable_content
        end
      end

      def destroy
        if @ascent_spray_wall_route.destroy
          render json: spray_wall_routes_ascent_response([ @ascent_spray_wall_route.spray_wall_route_id ]), status: :created
        else
          render json: { error: @ascent_spray_wall_route.errors }, status: :unprocessable_content
        end
      end

      private

      def spray_wall_routes_ascent_response(spray_wall_route_ids)
        route_ascents = {}
        gym_routes_ascents = AscentSprayWallRoute.where(user: @current_user, spray_wall_route_id: spray_wall_route_ids)
                                           .order(Arel.sql('FIELD(ascent_status, "onsight", "flash", "red_point", "sent", "repetition", "project")'))
        user_ascents = gym_routes_ascents.group_by(&:spray_wall_route_id)

        spray_wall_route_ids.each do |spray_wall_route_id|
          ascents = user_ascents[spray_wall_route_id]
          route_ascents[spray_wall_route_id] = ascents&.map do |ascent|
            {
                id: ascent.id,
                spray_wall_route_id: ascent.spray_wall_route_id,
                ascent_status: ascent.ascent_status,
                released_at: ascent.released_at
              }
          end || []
        end
        route_ascents
      end

      def set_ascent_spray_wall_route
        @ascent_spray_wall_route = AscentSprayWallRoute.find params[:id]
      end

      def ascent_spray_wall_route_params
        params.require(:ascent_spray_wall_route).permit(
          :ascent_status,
          :gym_grade_level,
          :gym_grade_sub_level,
          :min_grade_text,
          :spray_wall_route_id,
          :gym_id,
          :level,
          :comment,
          :released_at
        )
      end

      def ascent_comment_params
        params.require(:ascent_spray_wall_route).permit(
          ascent_comment: %i[id body]
        )
      end

      def ascent_user_params
        params.require(:ascent_user).permit(
          :user_id
        )
      end

      def protected_by_owner
        forbidden if @current_user.id != @ascent_spray_wall_route.user_id
      end
    end
  end
end
