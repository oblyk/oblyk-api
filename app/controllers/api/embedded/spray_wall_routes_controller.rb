# frozen_string_literal: true

module Api
  module Embedded
    class SprayWallRoutesController < EmbeddedController
      before_action :set_gym
      before_action :set_spray_wall

      def index
        page = params.fetch(:page, 1)
        order_by = params.fetch(:order_by, nil)
        direction = params.fetch(:direction, "asc") == "asc" ? "ASC" : "DESC"
        filters = parse_filters(params.fetch(:filters, []))

        spray_wall_routes = @spray_wall.spray_wall_routes
                                       .includes(:gym, :user, spray_wall: :gym, spray_wall_route_holds: :spray_wall_hold)

        filters.each do |filter|
          if filter["type"] == "style" && ClimbingStyle::STYLE_LIST.include?(filter["value"])
            spray_wall_routes = spray_wall_routes.where("JSON_CONTAINS(spray_wall_routes.styles, JSON_QUOTE(:style))", style: filter["value"])
          elsif filter["type"] == "user"
            spray_wall_routes = spray_wall_routes.where(user_id: filter["value"].to_s.to_i)
          elsif filter["type"] == "spray_wall_route_variants"
            spray_wall_routes = spray_wall_routes.where(spray_wall_route_parent_id: filter["value"].to_s.to_i)
          elsif filter["type"] == "hide_spray_wall_route_variants" && filter["value"] == true
            spray_wall_routes = spray_wall_routes.where(spray_wall_route_parent_id: nil)
          elsif filter["type"] == "spray_wall_hold"
            spray_wall_routes = spray_wall_routes.where(
              SprayWallRouteHold.where("spray_wall_route_holds.spray_wall_route_id = spray_wall_routes.id")
                                .where(spray_wall_hold_id: filter["value"].to_s.to_i)
                                .arel
                                .exists
            )
          end
        end

        # Order
        spray_wall_routes = case order_by
                            when "opened_at"
                              spray_wall_routes.order(Arel.sql("spray_wall_routes.created_at #{direction}"))
                            when "difficulty"
                              spray_wall_routes.order(Arel.sql("COALESCE(spray_wall_routes.level_index, spray_wall_routes.grade_value) #{direction}"))
                            when "ascents_count"
                              spray_wall_routes.order(Arel.sql("spray_wall_routes.ascents_count #{direction}"))
                            when "likes_count"
                              spray_wall_routes.order(Arel.sql("spray_wall_routes.likes_count #{direction}"))
                            when "comments_count"
                              spray_wall_routes.order(Arel.sql("spray_wall_routes.all_comments_count #{direction}"))
                            else
                              spray_wall_routes
                            end

        # Last order value: id, to have a stable order between pages when values are equal
        spray_wall_routes = spray_wall_routes.order("spray_wall_routes.id")

        spray_wall_routes = spray_wall_routes.page(page)

        serializer = ::Embedded::SprayWallRouteSerializer.new(
          spray_wall_routes,
          { include: %i[spray_wall_route_holds] }
        )

        render json: serializer.serializable_hash, status: :ok
      end

      def show
        spray_wall_route = @spray_wall.spray_wall_routes
                                      .includes(:gym, spray_wall: :gym, spray_wall_route_holds: :spray_wall_hold, user: { avatar_attachment: :blob })
                                      .find_by(id: params[:id])

        unless spray_wall_route
          render json: { error: "Spray wall route not found" }, status: :not_found
          return
        end

        serializer = ::Embedded::SprayWallRouteSerializer.new(
          spray_wall_route,
          {
            include: [ :spray_wall_route_holds, "spray_wall_route_holds.spray_wall_hold", :videos, :user ],
            params: {
              include_attachments: {
                User: %i[avatar]
              }
            }
          }
        )

        render json: serializer.serializable_hash, status: :ok
      end

      def available_filters
        styles = Hash.new(0)
        climbers = {}
        spray_wall_routes = @spray_wall.spray_wall_routes.includes(user: { avatar_attachment: :blob })

        spray_wall_routes.each do |spray_wall_route|
          spray_wall_route.styles&.each { |style| styles[style] += 1 }

          user = spray_wall_route.user
          climbers[user.id] ||= {
            id: user.id,
            full_name: user.full_name,
            spray_wall_routes_count: 0,
            attachments: {
              avatar: user.attachment_object(user.avatar)
            }
          }
          climbers[user.id][:spray_wall_routes_count] += 1
        end

        # Sort climbers by spray_wall_routes_count, then by full name
        climbers = climbers.values.sort_by do |climber|
          [
            -climber[:spray_wall_routes_count],
            I18n.transliterate(climber[:full_name].to_s).downcase
          ]
        end

        render json: { styles: styles, climbers: climbers }, status: :ok
      end

      private

      def set_gym
        @gym = Gym.where.not(assigned_at: nil).find_by id: params[:gym_id]

        render json: { error: "Gym not found" }, status: :not_found unless @gym
      end

      def set_spray_wall
        @spray_wall = @gym.spray_walls.published.find_by id: params[:spray_wall_id]

        render json: { error: "Spray wall not found" }, status: :not_found unless @spray_wall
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
