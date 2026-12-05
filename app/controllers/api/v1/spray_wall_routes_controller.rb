# frozen_string_literal: true

module Api
  module V1
    class SprayWallRoutesController < ApiController
      before_action :protected_by_session, except: %i[index show available_filters comments]
      before_action :set_current_user, only: %i[index show]
      before_action :set_gym
      before_action :set_spray_wall
      before_action :set_spray_wall_route, except: %i[index show create available_filters]
      before_action :protected_by_owner, only: %i[update destroy]
      before_action :protected_by_spray_wall_state, only: %i[create]

      def index
        order_by = params.fetch(:order_by, nil)
        direction = params.fetch(:direction, "asc") == "asc" ? "ASC" : "DESC"
        page = params.fetch(:page, 1).to_i
        filters = parse_filters(params.fetch(:filters, []))

        routes = @spray_wall.spray_wall_routes.includes(:gym, :spray_wall, :my_ascents, spray_wall_route_holds: :spray_wall_hold)

        filters.each do |filter|
          if filter["type"] == "style" && ClimbingStyle::STYLE_LIST.include?(filter["value"])
            routes = routes.where("JSON_CONTAINS(spray_wall_routes.styles, JSON_QUOTE(:style))", style: filter["value"])
          elsif filter["type"] == "user"
            routes = routes.where(user_id: filter["value"].to_i)
          elsif filter["type"] == "spray_wall_route_variants"
            routes = routes.where(spray_wall_route_parent_id: filter["value"].to_i)
          elsif filter["type"] == "hide_spray_wall_route_variants" && filter["value"] == true
            routes = routes.where(spray_wall_route_parent_id: nil)
          elsif filter["type"] == "spray_wall_hold"
            routes = routes.where(
              SprayWallRouteHold.where("spray_wall_route_holds.spray_wall_route_id = spray_wall_routes.id")
                                .where(spray_wall_hold_id: filter["value"].to_i)
                                .arel
                                .exists
            )
          end
        end

        routes = case order_by
                 when "opened_at"
                   routes.order(Arel.sql("spray_wall_routes.created_at #{direction}, spray_wall_routes.id"))
                 when "difficulty"
                   routes.order(Arel.sql("COALESCE(spray_wall_routes.level_index, spray_wall_routes.grade_value) #{direction}, spray_wall_routes.id"))
                 when "ascents_count"
                   routes.order(Arel.sql("spray_wall_routes.ascents_count #{direction}, spray_wall_routes.id"))
                 when "likes_count"
                   routes.order(Arel.sql("spray_wall_routes.likes_count #{direction}, spray_wall_routes.id"))
                 when "comments_count"
                   routes.order(Arel.sql("spray_wall_routes.all_comments_count #{direction}, spray_wall_routes.id"))
                 else
                   routes
                 end

        routes = routes.page(page)
        route_ids_with_other_users_ascents = Set.new
        route_ids_with_other_users_sent_ascents = Set.new
        if @current_user
          AscentSprayWallRoute.where(spray_wall_route_id: routes.map(&:id))
                              .where.not(user_id: @current_user.id)
                              .distinct
                              .pluck(:spray_wall_route_id, :ascent_status)
                              .each do |spray_wall_route_id, ascent_status|
            route_ids_with_other_users_ascents << spray_wall_route_id
            route_ids_with_other_users_sent_ascents << spray_wall_route_id if ascent_status != "project"
          end
        end
        render json: serializer(
          SprayWallRouteSerializer,
          routes,
          {
            include: %i[spray_wall_route_holds spray_wall_route_holds.spray_wall_hold my_ascents],
            params: {
              current_user: @current_user,
              route_ids_with_other_users_ascents: route_ids_with_other_users_ascents,
              route_ids_with_other_users_sent_ascents: route_ids_with_other_users_sent_ascents
            }
          }
        ), status: :ok
      end

      def show
        spray_wall_route = @spray_wall.spray_wall_routes
                                      .includes(:spray_wall_route_holds, :my_ascents, spray_wall_route_holds: :spray_wall_hold, spray_wall: :gym)
                                      .find(params[:id])
        render json: serializer(
          SprayWallRouteSerializer,
          spray_wall_route,
          {
            include: %i[spray_wall spray_wall_route_holds spray_wall_route_holds.spray_wall_hold user my_ascents],
            params: {
              current_user: @current_user,
              include_attachments: {
                SprayWall: %i[picture],
                User: %i[avatar]
              }
            }
          }
        ), status: :ok
      end

      def available_filters
        login? # Set current user

        styles = Hash.new(0)
        climbers = {}
        routes = @spray_wall.spray_wall_routes.includes(:user, user: { avatar_attachment: :blob })

        friend_ids = []
        friend_ids = @current_user.friends.pluck(:followable_id) if @current_user

        routes.each do |route|
          if route.styles.present?
            route.styles.each do |style|
              styles[style] += 1
            end
          end
          climbers[route.user.id] ||= {
            id: route.user.id,
            full_name: route.user.full_name,
            friend: friend_ids.include?(route.user.id),
            spray_wall_routes_count: 0,
            attachments: {
              avatar: route.user.attachment_object(route.user.avatar)
            }
          }
          climbers[route.user.id][:spray_wall_routes_count] += 1
        end

        # Sort climbers by 'friends', spray_wall_routes_count, and full name
        climbers = climbers.map(&:second)
        climbers.sort_by! do |climber|
          [
            climber[:friend] ? 0 : 1,
            -climber[:spray_wall_routes_count],
            I18n.transliterate(climber[:full_name].to_s).downcase
          ]
        end

        render json: { styles: styles, climbers: climbers }, status: :ok
      end

      def create
        spray_wall_route = SprayWallRoute.new(spray_wall_route_params)
        spray_wall_route.spray_wall = @spray_wall
        spray_wall_route.user = @current_user
        if spray_wall_route.save
          render json: serializer(
            SprayWallRouteSerializer,
            spray_wall_route,
            {
              include: %i[spray_wall_route_holds],
              params: { current_user: @current_user }
            }
          ), status: :ok
        else
          render json: { error: spray_wall_route.errors }, status: :unprocessable_content
        end
      end

      def update
        if @spray_wall_route.update(spray_wall_route_params)
          render json: serializer(
            SprayWallRouteSerializer,
            @spray_wall_route,
            {
              include: %i[spray_wall_route_holds],
              params: { current_user: @current_user }
            }
          ), status: :ok
        else
          render json: { error: @spray_wall_route.errors }, status: :unprocessable_content
        end
      end

      def destroy
        if @spray_wall_route.destroy
          head :no_content
        else
          render json: { error: @spray_wall_route.errors }, status: :unprocessable_content
        end
      end

      def ascents
        ascent_spray_wall_routes = @spray_wall_route.ascent_spray_wall_routes.includes(user: { avatar_attachment: :blob })
        render json: serializer(
          AscentSprayWallRouteSerializer,
          ascent_spray_wall_routes,
          { include: [ :user ], params: { include_attachments: { User: %i[avatar] } } }
        ), status: :ok
      end

      def comments
        comments = @spray_wall_route.comments.map do |comment|
          comment
        end
        @spray_wall_route.ascent_spray_wall_routes.where("comments_count > 0").find_each do |ascent|
          comments << ascent.ascent_comment
        end
        comments = comments.sort_by(&:created_at)
        render json: serializer(
          CommentSerializer,
          comments,
          { include: [ :user ], params: { include_attachments: { User: %i[avatar] } } }
        ), status: :ok
      end

      private

      def set_current_user
        login?
      end

      def set_gym
        @gym = Gym.find params[:gym_id]
      end

      def set_spray_wall
        @spray_wall = @gym.spray_walls.includes(picture_attachment: :blob).find params[:spray_wall_id]
      end

      def set_spray_wall_route
        @spray_wall_route = @spray_wall.spray_wall_routes.find params[:id]
      end

      def spray_wall_route_params
        params.require(:spray_wall_route).permit(
          :name,
          :comment,
          :level_index,
          :grade_text,
          :authorize_little_foot_holds,
          :authorize_volume_foot_holds,
          :sub_level,
          :circus,
          :spray_wall_route_parent_id,
          styles: [],
          spray_wall_route_holds_attributes: %i[spray_wall_hold_id hold_type hold_usage number]
        )
      end

      def protected_by_spray_wall_state
        return forbidden if @spray_wall.archived?
        return unless @spray_wall.draft
        return if @current_user.super_admin

        forbidden unless @gym.administered_by?(@current_user)
      end

      def protected_by_owner
        forbidden if @current_user.id != @spray_wall_route.user_id
      end

      def parse_filters(raw_filters)
        Array.wrap(raw_filters).filter_map do |raw_filter|
          filter = JSON.parse(raw_filter.to_s)
          filter if filter.is_a?(Hash)
        rescue JSON::ParserError
          nil
        end
      end
    end
  end
end
