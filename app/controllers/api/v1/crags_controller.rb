# frozen_string_literal: true

module Api
  module V1
    class CragsController < ApiController
      before_action :protected_by_super_admin, only: %i[destroy]
      before_action :protected_by_session, only: %i[create update]
      before_action :login?, only: %i[index geo_search advanced_search random show crags_around]
      before_action :set_crag, only: %i[show versions update guide_books_around areas_around geo_json_around destroy guides photos videos articles route_figures]

      def index
        crags = Crag.all
        crags = crags.where(id: params[:ids]) if params[:ids].present?
        if params[:latitude].present?
          latitude = params[:latitude].to_f
          longitude = params[:longitude].to_f
          crags = crags.order(Arel.sql(Crag.sanitize_sql([ "ST_DISTANCE_SPHERE(POINT(crags.longitude, crags.latitude), POINT(?, ?))", longitude, latitude ])))
        end
        crags = crags.order(Arel.sql("crags.ascent_users_count DESC, crags.ascents_count DESC")) if params[:order].present? && params[:order] == "popularity"
        # Always sorted by id in the end, so that a crag is never on two pages
        crags = crags.order(:id).page(params[:page]).per(limit_param(:per_page, 25))
        render json: crags_serializer(crags).merge(meta: pagination_meta(crags)), status: :ok
      end

      def search
        query = params.fetch(:query, nil)
        return head :no_content if query.blank?

        login? # set Current.user

        page = params.fetch(:page, 1).to_i
        per_page = limit_param(:per_page, 25)
        hits = Crag.includes(:user_crag_declaration, photo: { picture_attachment: :blob }, static_map_banner_attachment: :blob, static_map_attachment: :blob)
                   .search(
                     query,
                     page: page,
                     hits_per_page: per_page
                   )
        serializer = serializer(
          CragSerializer,
          hits,
          {
            params: {
              include_attachments: { Crag: %i[cover static_map static_map_banner] },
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

      def geo_search
        crags = Crag.geo_search(
          params[:latitude],
          params[:longitude],
          distance_param(:distance, 0)
        )
        render json: crags_serializer(crags), status: :ok
      end

      def advanced_search
        latitude = params.fetch(:latitude, nil)
        longitude = params.fetch(:longitude, nil)
        distance = params.fetch(:distance, 20).to_i * 1000
        distance = 50_000 if distance > 50_000
        max_approach_time = params.fetch(:max_approach_time, nil)
        orientation = params.fetch(:orientation, nil)
        climbing_type = params.fetch(:climbing_type, nil)
        season = params.fetch(:season, nil)
        grade = params.fetch(:grade, nil)

        crag_object = Crag.all

        # Approach time
        if max_approach_time.present?
          crag_object = crag_object.where(
            "max_approach_time <= :max_approach_time",
            max_approach_time: max_approach_time.to_i
          )
        end

        # Orientation
        if orientation.present?
          orientations = []

          orientations << "north OR north_east OR north_west" if filter_checked?(orientation, :north)
          orientations << "south OR south_east OR south_west" if filter_checked?(orientation, :south)
          orientations << "east OR north_east OR south_east" if filter_checked?(orientation, :east)
          orientations << "west OR north_west OR south_west" if filter_checked?(orientation, :west)

          crag_object = crag_object.where(orientations.join(" OR "))
        end

        # Climbing type
        if climbing_type.present?
          climbing_types = []
          climbing_types << "sport_climbing" if filter_checked?(climbing_type, :sport_climbing)
          climbing_types << "bouldering" if filter_checked?(climbing_type, :bouldering)
          climbing_types << "multi_pitch" if filter_checked?(climbing_type, :multi_pitch)
          climbing_types << "trad_climbing" if filter_checked?(climbing_type, :trad_climbing)
          climbing_types << "aid_climbing" if filter_checked?(climbing_type, :aid_climbing)
          climbing_types << "deep_water" if filter_checked?(climbing_type, :deep_water)
          climbing_types << "via_ferrata" if filter_checked?(climbing_type, :via_ferrata)

          crag_object = crag_object.where(climbing_types.join(" OR "))
        end

        # Season
        if season.present?
          seasons = []
          seasons << "summer" if filter_checked?(season, :summer)
          seasons << "autumn" if filter_checked?(season, :autumn)
          seasons << "winter" if filter_checked?(season, :winter)
          seasons << "spring" if filter_checked?(season, :spring)

          crag_object = crag_object.where(seasons.join(" OR "))
        end

        if grade.present?
          min_grade_value = Grade.to_value grade[:min]
          max_grade_value = Grade.to_value grade[:max]
          crag_object = crag_object.where("`crags`.`id` IN (SELECT DISTINCT c.id FROM crags c INNER JOIN crag_routes cr ON c.id = cr.crag_id WHERE cr.min_grade_value BETWEEN :min AND :max)", min: min_grade_value, max: max_grade_value)
        end

        # Localisation
        if latitude.present? && longitude.present?
          crag_object = crag_object.where(
            "ST_DISTANCE_SPHERE(POINT(crags.longitude, crags.latitude), POINT(:longitude, :latitude)) <= :limit",
            latitude: latitude.to_f,
            longitude: longitude.to_f,
            limit: distance
          )
          crag_object = crag_object.order(
            Arel.sql(Crag.sanitize_sql([ "ST_DISTANCE_SPHERE(POINT(crags.longitude, crags.latitude), POINT(?, ?))", longitude, latitude ]))
          )
        else
          crag_object = crag_object.limit(limit_param(:limit, 20))
        end

        crags = crag_object
        crag_statics = ::Statistics::CragStatistic.new
        crag_statics.crags = crags

        render json: {
          route_figures: crag_statics.route_figures,
          crag_with_levels: crag_statics.crag_with_levels(current_user: @current_user)
        }, status: :ok
      end

      def versions
        versions = @crag.versions
        render json: OblykVersion.index(versions), status: :ok
      end

      def random
        @crag = Crag.order(Arel.sql("RAND()")).first
        render json: crag_detail, status: :ok
      end

      def guide_books_around
        guide_ids = GuideBookPaperCrag.where(crag_id: crag_ids_around).distinct.pluck(:guide_book_paper_id)
        guide_book_papers = GuideBookPaper.where(id: guide_ids - @crag.guide_book_papers.pluck(:id))
        render json: guide_book_papers_serializer(guide_book_papers), status: :ok
      end

      def areas_around
        area_ids = AreaCrag.where(crag_id: crag_ids_around).distinct.pluck(:area_id)
        render json: areas_serializer(Area.where(id: area_ids - @crag.areas.pluck(:id))), status: :ok
      end

      def geo_json
        minimalistic = params.fetch(:minimalistic, false) != false
        last_updated_crag = Crag.order(updated_at: :desc).first

        climbing_style = params.fetch(:climbing_style, nil)
        altitude = params.fetch(:altitude, nil)
        altitude_switch = params.fetch(:altitudeSwitch, nil)
        grade_range = params[:gradeRange]
        orientations = params[:orientations]
        have_filter = climbing_style.present? || (altitude.present? && altitude_switch.present?) || grade_range.present? || orientations.present?

        json_features = []
        if have_filter
          crags = Crag.all

          # Climbing Type filter
          if Climb::CRAG_LIST.include?(climbing_style) && climbing_style.present?
            crags = case climbing_style
                    when "sport_climbing" then crags.where(sport_climbing: true)
                    when "bouldering"     then crags.where(bouldering: true)
                    when "multi_pitch"    then crags.where(multi_pitch: true)
                    when "trad_climbing"  then crags.where(trad_climbing: true)
                    when "aid_climbing"   then crags.where(aid_climbing: true)
                    when "deep_water"     then crags.where(deep_water: true)
                    when "via_ferrata"    then crags.where(via_ferrata: true)
                    end
          end

          if altitude.present? && altitude_switch.present?
            crags = crags.where(crags: { elevation: altitude.to_i.. }) if altitude_switch == "above"
            crags = crags.where(crags: { elevation: ..altitude.to_i }) if altitude_switch == "below"
          end

          if grade_range.present?
            min = grade_range[0].to_i
            max = grade_range[1].to_i
            if min.positive? && max == 52 # starting from
              crags = crags.where("EXISTS (SELECT 1 FROM crag_routes cr WHERE cr.crag_id = crags.id AND cr.min_grade_value >= :min)", min: min + 1)
            elsif min.zero? && max < 52
              crags = crags.where("EXISTS (SELECT 1 FROM crag_routes cr WHERE cr.crag_id = crags.id AND (cr.min_grade_value <= :max OR cr.max_grade_value <= :max + 1))", max: max + 1)
            elsif min.positive? && max < 52
              crags = crags.where("EXISTS (SELECT 1 FROM crag_routes cr WHERE cr.crag_id = crags.id AND cr.min_grade_value BETWEEN :min - 3 AND :min + 3)", min: min + 1)
              crags = crags.where("EXISTS (SELECT 1 FROM crag_routes cr WHERE cr.crag_id = crags.id AND cr.min_grade_value BETWEEN :max - 2 AND :max + 2)", max: max + 1)
            end
          end

          if orientations.present?
            orientations_filter = []
            orientations_filter << "north OR north_east OR north_west" if orientations.include?("north")
            orientations_filter << "south OR south_east OR south_west" if orientations.include?("south")
            orientations_filter << "east OR north_east OR south_east" if orientations.include?("east")
            orientations_filter << "west OR north_west OR south_west" if orientations.include?("west")
            crags = crags.where(orientations_filter.join(" OR "))
          end
          # Create geo json
          crags.each do |crag|
            json_features << crag.to_geo_json(minimalistic: true)
          end
        else
          json_features = Rails.cache.fetch("#{last_updated_crag.cache_key_with_version}/#{'minimalistic_' if minimalistic}crags_geo_json", expires_in: 1.day) do
            geo_json_features(minimalistic)
          end
        end

        json = {
          type: "FeatureCollection",
          crs: {
            type: "name",
            properties: {
              name: "urn"
            }
          },
          features: json_features
        }
        render json: json, status: :ok
      end

      def geo_json_around
        minimalistic = params.fetch(:minimalistic, false) != false
        crags_around = if minimalistic
                         Crag.includes(photo: { picture_attachment: :blob }).geo_search(@crag.latitude, @crag.longitude, 50)
                       else
                         Crag.geo_search(@crag.latitude, @crag.longitude, 50)
                       end

        # Crags around this crag
        features = crags_around.map do |crag|
          crag.to_geo_json(minimalistic: minimalistic)
        end

        # Crag sectors
        crag_sectors = if minimalistic
                         @crag.crag_sectors
                       else
                         @crag.crag_sectors.includes(photo: { picture_attachment: :blob })
                       end
        crag_sectors.each do |sector|
          next unless sector.latitude

          features << sector.to_geo_json
        end

        # Crag parks
        @crag.parks.each do |park|
          features << park.to_geo_json(minimalistic: minimalistic)
        end

        # Crag approaches
        @crag.approaches.each do |approach|
          features << approach.to_geo_json(minimalistic: minimalistic)
        end

        # Rock Bars
        @crag.rock_bars.each do |rock_bar|
          features << rock_bar.to_geo_json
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

      def additional_geo_json_features
        crags = Crag.includes(:crag_sectors, :parks, :approaches, :rock_bars).where(id: params[:ids])
        features = []

        crags.find_each do |crag|
          rock_bar_sector_ids = []
          # Rock Bars
          crag.rock_bars.each do |rock_bar|
            rock_bar_sector_ids << rock_bar.crag_sector_id
            features << rock_bar.to_geo_json
          end

          # Sectors
          crag.crag_sectors.each do |sector|
            next unless sector.latitude
            next if rock_bar_sector_ids.include? sector.id

            features << sector.to_geo_json
          end

          # Parks
          crag.parks.each do |park|
            features << park.to_geo_json(minimalistic: true)
          end

          # Crag approaches
          crag.approaches.each do |approach|
            features << approach.to_geo_json(minimalistic: true)
          end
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
        render json: crag_detail, status: :ok
      end

      def guides
        papers = @crag.guide_book_papers.includes(cover_attachment: :blob).order(publication_year: :desc)
        pdfs = @crag.guide_book_pdfs.includes(:user, pdf_file_attachment: :blob)
        webs = @crag.guide_book_webs.includes(:user)
        guides = papers.map do |paper|
          {
            guide_type: "GuideBookPaper",
            guide: GuideBookPaperSerializer.new(paper, params: guide_book_paper_list_params).flat_hash
          }
        end

        pdfs.each do |pdf|
          guides << {
            guide_type: "GuideBookPdf",
            guide: GuideBookPdfSerializer.new(pdf, include: [ :user ]).flat_hash
          }
        end

        webs.each do |web|
          guides << {
            guide_type: "GuideBookWeb",
            guide: GuideBookWebSerializer.new(web, include: [ :user ]).flat_hash
          }
        end
        render json: guides, status: :ok
      end

      def photos
        page = params.fetch(:page, 1)
        photos = Photo.where(
          '(illustrable_type = "Crag" AND illustrable_id = :crag_id) OR
           (illustrable_type = "CragSector" AND illustrable_id IN (SELECT id FROM crag_sectors WHERE crag_id = :crag_id)) OR
           (illustrable_type = "CragRoute" AND illustrable_id IN (SELECT id FROM crag_routes WHERE crag_id = :crag_id))',
          crag_id: @crag.id
        )
                      .order(posted_at: :desc)
                      .page(page)
        render json: photos_serializer(photos), status: :ok
      end

      def videos
        videos = Crag.includes(:videos, crag_routes: :videos, user: { avatar_attachment: :blob }).find(params[:id]).all_videos
        render json: serializer(
          VideoSerializer,
          videos,
          { include: %i[user], params: { include_attachments: { User: %i[avatar] } } }
        ), status: :ok
      end

      def articles
        render json: articles_serializer(@crag.articles.published), status: :ok
      end

      def route_figures
        render json: @crag.route_figures, status: :ok
      end

      def crags_around
        distance = distance_param(:distance, 20)
        crags = Crag.geo_search(params[:latitude], params[:longitude], distance)
        render json: crags_serializer(crags), status: :ok
      end

      def create
        @crag = Crag.new(crag_params)
        @crag.user = @current_user
        if @crag.save
          render json: crag_detail, status: :ok
        else
          render json: { error: @crag.errors }, status: :unprocessable_content
        end
      end

      def update
        if @crag.update(crag_params)
          render json: crag_detail, status: :ok
        else
          render json: { error: @crag.errors }, status: :unprocessable_content
        end
      end

      def destroy
        @crag.destroy
        head :no_content
      end

      private

      # advanced_search only reads, but the app sends its filters by POST
      def public_reading?
        super || action_name == "advanced_search"
      end

      # In a GET request, `false` is received as a text
      def filter_checked?(filter, key)
        ActiveModel::Type::Boolean.new.cast(filter[key])
      end

      def crag_detail
        serializer(
          CragSerializer,
          @crag,
          {
            include: [ :user ],
            params: {
              current_user: @current_user,
              with_details: [ :Crag ],
              with_photo: true,
              include_attachments: { Crag: %i[cover static_map static_map_banner], User: %i[avatar] }
            }
          }
        )
      end

      def crag_ids_around
        Crag.geo_search(@crag.latitude, @crag.longitude, 50).pluck(:id)
      end

      def geo_json_features(minimalistic)
        features = []

        if minimalistic
          Crag.select(:id, :name, :sport_climbing, :multi_pitch, :trad_climbing, :aid_climbing, :bouldering, :deep_water, :via_ferrata, :longitude, :latitude, :updated_at).find_each do |crag|
            features << crag.to_geo_json(minimalistic: true)
          end
        else
          Crag.includes(photo: { picture_attachment: :blob }).find_each do |crag|
            features << crag.to_geo_json
          end
        end
        features
      end

      def set_crag
        @crag = Crag.find params[:id]
      end

      def crag_params
        params.require(:crag).permit(
          :name,
          :rain,
          :sun,
          :latitude,
          :longitude,
          :code_country,
          :country,
          :city,
          :region,
          :sport_climbing,
          :bouldering,
          :multi_pitch,
          :trad_climbing,
          :aid_climbing,
          :deep_water,
          :via_ferrata,
          :north,
          :north_east,
          :east,
          :south_east,
          :south,
          :south_west,
          :west,
          :north_west,
          :summer,
          :autumn,
          :winter,
          :spring,
          :photo_id,
          rocks: %i[]
        )
      end
    end
  end
end
