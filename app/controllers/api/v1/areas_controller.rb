# frozen_string_literal: true

module Api
  module V1
    class AreasController < ApiController
      before_action :protected_by_session, only: %i[create update destroy add_crag remove_crag]
      before_action :protected_by_super_admin, only: %i[destroy]
      before_action :login?, only: %i[crags crags_figures]
      before_action :set_area, only: %i[show crags crags_figures guide_book_papers geo_json photos add_crag remove_crag update destroy]

      def index
        areas = Area.order(:id).page(params[:page]).per(limit_param(:per_page, 25))
        render json: areas_serializer(areas).merge(meta: pagination_meta(areas)), status: :ok
      end

      def search
        query = params.fetch(:query, nil)
        return head :no_content if query.blank?

        page = params.fetch(:page, 1).to_i
        per_page = limit_param(:per_page, 25)

        hits = Area.search(query, page: page, hits_per_page: per_page)
        serializer = serializer(
          AreaSerializer,
          hits,
          {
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

      def crags
        render json: crags_serializer(@area.crags), status: :ok
      end

      def crags_figures
        crag_statics = ::Statistics::CragStatistic.new
        crag_statics.crags = @area.crags

        render json: {
          route_figures: crag_statics.route_figures,
          crag_with_levels: crag_statics.crag_with_levels(current_user: @current_user)
        }, status: :ok
      end

      def guide_book_papers
        crags = @area.crags
        guide_book_crags = GuideBookPaperCrag.where(crag_id: crags.pluck(:id))
        guide_books = GuideBookPaper.where(id: guide_book_crags.pluck(:guide_book_paper_id))
        render json: guide_book_papers_serializer(guide_books), status: :ok
      end

      def geo_json
        minimalistic = params.fetch(:minimalistic, false) != false
        features = []

        # Crags
        crags = minimalistic ?
                  @area.crags.includes(:parks, :approaches, :crag_sectors) :
                  @area.crags.includes(:parks, :approaches, crag_sectors: { photo: { picture_attachment: :blob } }, photo: { picture_attachment: :blob })
        crags.each do |crag|
          # Crag sectors
          crag.crag_sectors.each do |sector|
            next unless sector.latitude

            features << sector.to_geo_json
          end

          # Crag parks
          crag.parks.each do |park|
            features << park.to_geo_json(minimalistic: minimalistic)
          end

          # Crag approaches
          crag.approaches.each do |approach|
            features << approach.to_geo_json(minimalistic: minimalistic)
          end

          features << crag.to_geo_json(minimalistic: minimalistic)
        end

        render json: {
          type: "FeatureCollection",
          crs: {
            type: "name",
            properties: {
              name: "urn"
            }
          },
          features: features
        }, status: :ok
      end

      def show
        render json: area_detail_serializer(@area), status: :ok
      end

      def photos
        page = params.fetch(:page, 1)
        photos = Photo.where(
          '(illustrable_type = "Crag" AND illustrable_id IN (SELECT crag_id FROM area_crags WHERE area_id = :area)) OR
           (illustrable_type = "CragSector" AND illustrable_id IN (SELECT id FROM crag_sectors WHERE crag_id IN (SELECT crag_id FROM area_crags WHERE area_id = :area))) OR
           (illustrable_type = "CragRoute" AND illustrable_id IN (SELECT id FROM crag_routes WHERE crag_id IN (SELECT crag_id FROM area_crags WHERE area_id = :area)))',
          area: @area.id
        )
                      .order(posted_at: :desc)
                      .page(page)
        render json: photos_serializer(photos), status: :ok
      end

      def create
        @area = Area.new(area_params)
        @area.user = @current_user
        if @area.save
          render json: area_detail_serializer(@area), status: :ok
        else
          render json: { error: @area.errors }, status: :unprocessable_content
        end
      end

      def update
        if @area.update(area_params)
          render json: area_detail_serializer(@area), status: :ok
        else
          render json: { error: @area.errors }, status: :unprocessable_content
        end
      end

      def destroy
        if @area.destroy
          render json: {}, status: :ok
        else
          render json: { error: @area.errors }, status: :unprocessable_content
        end
      end

      def add_crag
        area_crag = AreaCrag.new(
          area_id: @area.id,
          crag_id: crag_params[:crag_id]
        )

        if area_crag.save
          render json: area_detail_serializer(@area), status: :ok
        else
          render json: { error: area_crag.errors }, status: :unprocessable_content
        end
      end

      def remove_crag
        area_crag = @area.area_crags.find_by crag_id: crag_params[:crag_id]
        return head :not_found if area_crag.nil?

        if area_crag.delete
          render json: area_detail_serializer(@area), status: :ok
        else
          render json: { error: area_crag.errors }, status: :unprocessable_content
        end
      end

      private

      def set_area
        @area = Area.find params[:id]
      end

      def crag_params
        params.require(:area).permit(
          :crag_id
        )
      end

      def area_params
        params.require(:area).permit(
          :name,
          :photo_id
        )
      end
    end
  end
end
