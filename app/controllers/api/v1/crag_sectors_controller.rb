# frozen_string_literal: true

module Api
  module V1
    class CragSectorsController < ApiController
      before_action :protected_by_super_admin, only: %i[destroy]
      before_action :protected_by_session, only: %i[create update]
      before_action :set_crag_sector, only: %i[show photos videos versions update destroy route_figures]
      before_action :set_crag, only: %i[index geo_json_around create update]

      def index
        login? # Set Current.user

        crag_sectors = @crag.crag_sectors
                            .includes(crag: [ :user_crag_declaration, { photo: { picture_attachment: :blob } } ], photo: { picture_attachment: :blob })
                            .order(:name)
        render json: serializer(
          CragSectorSerializer,
          crag_sectors,
          { include: [ :crag ], params: { current_user: @current_user, with_photo: true } }
        ), status: :ok
      end

      def geo_json_around
        features = []

        features << @crag.to_geo_json

        @crag.crag_sectors.each do |sector|
          next if sector.latitude.blank? || sector.id.to_s == params.fetch("exclude_id", nil)

          features << sector.to_geo_json
        end

        # Crag parks
        @crag.parks.each do |park|
          features << park.to_geo_json
        end

        # Crag approaches
        @crag.approaches.each do |approach|
          features << approach.to_geo_json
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
        login? # Set Current.user

        render json: crag_sector_detail, status: :ok
      end

      def versions
        versions = @crag_sector.versions
        render json: OblykVersion.index(versions), status: :ok
      end

      def photos
        page = params.fetch(:page, 1)
        photos = Photo.where(
          '(illustrable_type = "CragSector" AND illustrable_id = :crag_sector_id) OR
           (illustrable_type = "CragRoute" AND illustrable_id IN (SELECT id FROM crag_routes WHERE crag_sector_id = :crag_sector_id))',
          crag_sector_id: @crag_sector.id
        )
                      .order(posted_at: :desc)
                      .page(page)
        render json: photos_serializer(photos), status: :ok
      end

      def videos
        videos = @crag_sector.all_videos
        render json: serializer(
          VideoSerializer,
          videos,
          { include: %i[user], params: { include_attachments: { User: %i[avatar] } } }
        ), status: :ok
      end

      def route_figures
        render json: @crag_sector.route_figures, status: :ok
      end

      def create
        @crag_sector = CragSector.new(crag_sector_params)
        @crag_sector.crag = @crag
        @crag_sector.user = @current_user
        if @crag_sector.save
          render json: crag_sector_detail, status: :ok
        else
          render json: { error: @crag_sector.errors }, status: :unprocessable_content
        end
      end

      def update
        if @crag_sector.update(crag_sector_params)
          render json: crag_sector_detail, status: :ok
        else
          render json: { error: @crag_sector.errors }, status: :unprocessable_content
        end
      end

      def destroy
        if @crag_sector.destroy
          render json: {}, status: :ok
        else
          render json: { error: @crag_sector.errors }, status: :unprocessable_content
        end
      end

      private

      def crag_sector_detail
        serializer(
          CragSectorSerializer,
          @crag_sector,
          {
            include: %i[crag user],
            params: {
              current_user: @current_user,
              with_details: [ :CragSector ],
              with_photo: true,
              include_attachments: { Crag: %i[static_map static_map_banner cover] }
            }
          }
        )
      end

      def set_crag_sector
        # A deleted crag keeps its sectors, which are then not found
        @crag_sector = CragSector.joins(:crag).includes(:user).find params[:id]
      end

      def set_crag
        @crag = Crag.find params[:crag_id]
      end

      def crag_sector_params
        params.require(:crag_sector).permit(
          :name,
          :description,
          :rain,
          :sun,
          :latitude,
          :longitude,
          :north,
          :north_east,
          :east,
          :south_east,
          :south,
          :south_west,
          :west,
          :north_west,
          :photo_id
        )
      end
    end
  end
end
