# frozen_string_literal: true

module Api
  module V1
    class CragRoutesController < ApiController
      # Everything read by CragRouteSerializer in the lists
      SERIALIZED_ASSOCIATIONS = [ { crag: :user_crag_declaration, crag_sector: :crag, photo: { picture_attachment: :blob } } ].freeze

      before_action :protected_by_super_admin, only: %i[destroy]
      before_action :protected_by_session, only: %i[create update suggested_routes]
      before_action :set_crag_route, only: %i[show photos videos versions update destroy]
      before_action :set_crag_sector, only: %i[index search search_by_grades]
      before_action :set_crag, only: %i[index search search_by_grades]
      before_action :set_area, only: %i[index search_by_grades]

      def index
        login? # Set Current.user

        crag = @crag_sector&.crag || @crag
        order_by = params.fetch(:order_by, "difficulty_desc")
        order_by = "name" if crag && !user_can_see_grade?(crag) && %w[difficulty_desc difficulty_asc].include?(order_by) # If the visitor can not be see grade, we force the list to be sorted by name because the ratings are hidden

        order = case order_by
                when "difficulty_desc"
                  "crag_routes.max_grade_value DESC, crag_routes.name, crag_routes.id"
                when "difficulty_asc"
                  "crag_routes.max_grade_value ASC, crag_routes.name, crag_routes.id"
                when "note"
                  "crag_routes.note DESC, crag_routes.name, crag_routes.id"
                when "popularity"
                  "crag_routes.ascent_users_count DESC, crag_routes.ascents_count DESC, crag_routes.name, crag_routes.id"
                else
                  "crag_routes.name, crag_routes.id"
                end

        crag_routes = if @crag
                        @crag.crag_routes
                      elsif @crag_sector
                        @crag_sector.crag_routes
                      elsif @area
                        @area.crag_routes
                      else
                        CragRoute.where(crag_id: params[:crag_id])
                      end

        crag_routes = crag_routes.order(order)
        return render json: crag_routes_serializer(crag_routes), status: :ok if params[:page] == "all" && !Current.organization.third_party?

        crag_routes = crag_routes.page(params.fetch(:page, 1)).per(params.fetch(:page_limit, 25))
        render json: crag_routes_serializer(crag_routes).merge(meta: pagination_meta(crag_routes)), status: :ok
      end

      def suggested_routes
        ascents_count = AscentCragRoute.where(user_id: @current_user.id).count
        min_max = AscentCragRoute.select("MIN(min_grade_value) AS min_grade_value, MAX(max_grade_value) AS max_grade_value").find_by(user_id: @current_user.id) if ascents_count.positive?

        crag_routes = CragRoute.where('EXISTS (SELECT * FROM follows WHERE followable_type = "Crag" AND followable_id = crag_routes.crag_id AND follows.user_id = :user_id)', user_id: @current_user.id)
                               .where.not("EXISTS (SELECT * FROM ascents WHERE ascents.crag_route_id = crag_routes.id AND ascents.user_id = :user_id)", user_id: @current_user.id)
        crag_routes = crag_routes.where(max_grade_value: [ min_max[:min_grade_value]..(min_max[:max_grade_value] + 1) ]) if min_max
        crag_routes = crag_routes.order(Arel.sql("ascent_users_count DESC, note_count DESC"))
                                 .page(params.fetch(:page, 1))
                                 .per(params.fetch(:page_limit, 25))

        render json: crag_routes_serializer(crag_routes), status: :ok
      end

      def search
        query = params.fetch(:query, nil)
        return head :no_content if query.blank?

        login? # Set current user

        page = params.fetch(:page, 1).to_i
        per_page = limit_param(:per_page, 25)

        hits = CragRoute.includes(SERIALIZED_ASSOCIATIONS)
        hits = if @crag_sector
                 hits.search(query, filter: "crag_sector_id = #{@crag_sector.id}", page: page, hits_per_page: per_page)
               elsif @crag
                 hits.search(query, filter: "crag_id = #{@crag.id}", page: page, hits_per_page: per_page)
               else
                 hits.search(query, page: page, hits_per_page: per_page)
               end

        serializer = serializer(
          CragRouteSerializer,
          hits,
          {
            include: %i[crag crag_sector],
            params: {
              current_user: @current_user
            },
            meta: {
              query: query,
              current_page: hits.current_page,
              total_pages: hits.total_pages,
              total_count: hits.total_count,
              next_page: hits.next_page,
              prev_page: hits.prev_page
            }
          }
        )
        render json: serializer, status: :ok
      end

      def search_by_grades
        grade_params = params[:grade]
        return head :no_content if grade_params.blank?

        login? # Set Current.user

        (1..9).each do |level|
          grade_params = "#{level}a #{level}c+" if grade_params == level.to_s
        end
        grades = grade_params.split
        min_grade = Grade.to_value grades.first
        max_grade = grades[1] ? Grade.to_value(grades[1]) : min_grade
        sql_query = "(crag_routes.min_grade_value BETWEEN :min AND :max) OR (crag_routes.max_grade_value BETWEEN :min AND :max)"

        crag_routes = if @crag_sector
                        CragRoute.where(crag_sector: @crag_sector)
                                 .where(sql_query, min: min_grade, max: max_grade)
                                 .order(:min_grade_value)
                      elsif @crag
                        CragRoute.where(crag: @crag)
                                 .where(sql_query, min: min_grade, max: max_grade)
                                 .order(:min_grade_value)
                      elsif @area
                        @area.crag_routes
                             .where(sql_query, min: min_grade, max: max_grade)
                             .order(:min_grade_value)
                      else
                        CragRoute.where(sql_query, min: min_grade, max: max_grade)
                                 .order(:min_grade_value)
                      end

        render json: crag_routes_serializer(crag_routes), status: :ok
      end

      def versions
        versions = @crag_route.versions
        render json: OblykVersion.index(versions), status: :ok
      end

      def photos
        page = params.fetch(:page, 1)
        photos = @crag_route.photos
                            .order(posted_at: :desc)
                            .page(page)
        render json: photos_serializer(photos), status: :ok
      end

      def videos
        videos = @crag_route.videos.includes(user: { avatar_attachment: :blob })
        render json: serializer(
          VideoSerializer,
          videos,
          { include: %i[user], params: { include_attachments: { User: %i[avatar] } } }
        ), status: :ok
      end

      def random
        login? # Set Current.user

        @crag_route = CragRoute.joins(:crag).order(Arel.sql("RAND()")).first
        render json: crag_route_detail, status: :ok
      end

      def show
        login? # Set Current.user

        render json: crag_route_detail, status: :ok
      end

      def create
        @crag_route = CragRoute.new(crag_route_params)
        @crag_route.user = @current_user
        if @crag_route.save
          render json: crag_route_detail, status: :ok
        else
          render json: { error: @crag_route.errors }, status: :unprocessable_content
        end
      end

      def update
        if @crag_route.update(crag_route_params)
          render json: crag_route_detail, status: :ok
        else
          render json: { error: @crag_route.errors }, status: :unprocessable_content
        end
      end

      def destroy
        @crag_route.destroy
        head :no_content
      end

      private

      def crag_routes_serializer(crag_routes)
        serializer(
          CragRouteSerializer,
          crag_routes.includes(SERIALIZED_ASSOCIATIONS),
          { include: %i[crag crag_sector], params: { current_user: @current_user } }
        )
      end

      def crag_route_detail
        serializer(
          CragRouteSerializer,
          @crag_route,
          {
            include: %i[crag crag_sector user],
            params: {
              current_user: @current_user,
              with_details: [ :CragRoute ],
              with_photo: true,
              include_attachments: { Crag: %i[static_map static_map_banner cover] }
            }
          }
        )
      end

      def user_can_see_grade?(crag)
        return true if crag.grade_protection_level.zero?
        return false unless @current_user
        return true if crag.grade_protection_level == 1

        user_declaration_level = crag.user_crag_declaration&.equivalent_level || 0
        return true if user_declaration_level >= crag.grade_protection_level
        false
      end

      def set_crag_sector
        @crag_sector = CragSector.find_by id: params[:crag_sector_id]
      end

      def set_crag
        @crag = Crag.find_by id: params[:crag_id]
      end

      def set_area
        @area = Area.find_by id: params[:area_id]
      end

      def set_crag_route
        # A deleted crag keeps its routes, which are then not found
        @crag_route = CragRoute.joins(:crag).find params[:id]
      end

      def crag_route_params
        params.require(:crag_route).permit(
          :name,
          :height,
          :open_year,
          :opener,
          :climbing_type,
          :incline_type,
          :reception_type,
          :start_type,
          :crag_id,
          :crag_sector_id,
          :photo_id,
          sections: [
            :climbing_type,
            :description,
            :grade,
            :height,
            :bolt_count,
            :bolt_type,
            :anchor_type,
            :incline_type,
            :start_type,
            :reception_type,
            { tags: [] }
          ]
        )
      end
    end
  end
end
