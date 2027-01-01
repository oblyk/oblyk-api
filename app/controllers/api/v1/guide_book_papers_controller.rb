# frozen_string_literal: true

module Api
  module V1
    class GuideBookPapersController < ApiController
      include UploadVerification
      include ImageParamsConvert

      before_action :protected_by_super_admin, only: %i[destroy]
      before_action :protected_by_session, only: %i[create update add_crag remove_crag add_cover remove_cover]
      before_action :login?, only: %i[crags crags_figures alternatives around]
      before_action :set_guide_book_paper, only: %i[crags crags_figures photos links versions geo_json alternatives show update destroy add_crag remove_crag add_cover remove_cover articles]

      def index
        order = params.fetch(:order, "publication_year")
        crag_id = params.fetch :crag_id, nil
        guide_book_papers = GuideBookPaper.all
        guide_book_papers = guide_book_papers.joins(:guide_book_paper_crags).where(guide_book_paper_crags: { crag_id: params[:crag_id] }) if crag_id

        guide_book_papers = guide_book_papers.order(publication_year: :desc) if order == "publication_year"
        guide_book_papers = guide_book_papers.order(follows_count: :desc) if order == "popularity"
        guide_book_papers = guide_book_papers.order(name: :asc) if order == "name"
        # Always sorted by id in the end, so that a guide book is never on two pages
        guide_book_papers = guide_book_papers.order(:id).page(params[:page]).per(limit_param(:per_page, 25))

        render json: guide_book_papers_serializer(guide_book_papers).merge(meta: pagination_meta(guide_book_papers)), status: :ok
      end

      def grouped
        group = params.fetch(:group, "publication_year")
        direction = params.fetch(:direction, "desc")
        groups = {}

        case group
        when "publication_year"
          guides = GuideBookPaper.includes(cover_attachment: :blob).order(publication_year: direction)
          guides.each do |guide|
            groups["year-#{guide.publication_year}"] ||= { title: guide.publication_year, guides: [] }
            groups["year-#{guide.publication_year}"][:guides] << flat_guide(guide)
          end
        when "alphabetic"
          guides = GuideBookPaper.includes(cover_attachment: :blob).order(name: direction)
          guides.each do |guide|
            groups[guide.name.first] ||= { title: guide.name.first, guides: [] }
            groups[guide.name.first][:guides] << flat_guide(guide)
          end
        end

        render json: groups, status: :ok
      end

      def crags
        render json: crags_serializer(@guide_book_paper.crags), status: :ok
      end

      def crags_figures
        crag_statics = ::Statistics::CragStatistic.new
        crag_statics.crags = @guide_book_paper.crags

        render json: {
          route_figures: crag_statics.route_figures,
          crag_with_levels: crag_statics.crag_with_levels(current_user: @current_user)
        }, status: :ok
      end

      def versions
        versions = @guide_book_paper.versions
        render json: OblykVersion.index(versions), status: :ok
      end

      def search
        query = params.fetch(:query, nil)
        return head :no_content if query.blank?

        page = params.fetch(:page, 1).to_i
        per_page = limit_param(:per_page, 25)

        hits = GuideBookPaper.includes(cover_attachment: :blob)
                             .search(
                               query,
                               page: page,
                               hits_per_page: per_page
                             )
        serializer = serializer(
          GuideBookPaperSerializer,
          hits,
          {
            params: { include_attachments: { GuideBookPaper: %i[cover] } },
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

      def geo_json
        minimalistic = params.fetch(:minimalistic, false) != false
        crags = minimalistic ? @guide_book_paper.crags : @guide_book_paper.crags.includes(photo: { picture_attachment: :blob })
        features = crags.map do |crag|
          crag.to_geo_json(minimalistic: minimalistic)
        end

        place_of_sales = minimalistic ? @guide_book_paper.place_of_sales : @guide_book_paper.place_of_sales.includes(:user)
        place_of_sales.where.not(latitude: nil)
                      .where.not(longitude: nil)
                      .find_each do |place_of_sale|
          features << place_of_sale.to_geo_json(minimalistic: minimalistic)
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

      def geo_index
        features = GuideBookPaper.select("guide_book_papers.*, crags.latitude, crags.longitude")
                                 .where(next_guide_book_paper_id: nil)
                                 .includes(:crags, cover_attachment: :blob)
                                 .references(:crags)
                                 .all
                                 .map(&:to_geo_json)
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

      def photos
        page = params.fetch(:page, 1)
        photos = Photo.where(
          '(illustrable_type = "Crag" AND illustrable_id IN (SELECT crag_id FROM guide_book_paper_crags WHERE guide_book_paper_id = :guide_book_paper_id)) OR
           (illustrable_type = "CragSector" AND illustrable_id IN (SELECT id FROM crag_sectors WHERE crag_id IN (SELECT crag_id FROM guide_book_paper_crags WHERE guide_book_paper_id = :guide_book_paper_id))) OR
           (illustrable_type = "CragRoute" AND illustrable_id IN (SELECT id FROM crag_routes WHERE crag_id IN (SELECT crag_id FROM guide_book_paper_crags WHERE guide_book_paper_id = :guide_book_paper_id)))',
          guide_book_paper_id: @guide_book_paper.id
        )
                      .order(posted_at: :desc)
                      .page(page)
        render json: photos_serializer(photos), status: :ok
      end

      def links
        render json: serializer(LinkSerializer, @guide_book_paper.links.includes(:user), { include: [ :user ] }), status: :ok
      end

      def articles
        render json: articles_serializer(@guide_book_paper.articles.published), status: :ok
      end

      def alternatives
        crags = @guide_book_paper.crags.includes(*crag_list_associations, guide_book_papers: { cover_attachment: :blob }).order(:id)
        alternatives = crags.map do |crag|
          guides = crag.guide_book_papers.reject { |guide| guide.id == @guide_book_paper.id }
          {
            crag: flat_crag(crag),
            guides: guides.sort_by { |guide| [ -guide.publication_year.to_i, guide.id ] }.map { |guide| flat_guide(guide) }
          }
        end

        render json: alternatives, status: :ok
      end

      def show
        render json: guide_book_paper_detail, status: :ok
      end

      def create
        @guide_book_paper = GuideBookPaper.new(guide_book_params)
        @guide_book_paper.user = @current_user
        if @guide_book_paper.save
          crag_id = params[:guide_book_paper].fetch(:add_crag_id, nil)
          if crag_id
            GuideBookPaperCrag.create(
              crag_id: crag_id,
              guide_book_paper_id: @guide_book_paper.id,
              user: @current_user
            )
          end
          render json: guide_book_paper_detail, status: :ok
        else
          render json: { error: @guide_book_paper.errors }, status: :unprocessable_content
        end
      end

      def update
        if @guide_book_paper.update(guide_book_params)
          render json: guide_book_paper_detail, status: :ok
        else
          render json: { error: @guide_book_paper.errors }, status: :unprocessable_content
        end
      end

      def destroy
        if @guide_book_paper.destroy
          render json: {}, status: :ok
        else
          render json: { error: @guide_book_paper.errors }, status: :unprocessable_content
        end
      end

      def add_crag
        guide_book_paper_crag = GuideBookPaperCrag.new(
          guide_book_paper_id: @guide_book_paper.id,
          crag_id: crag_params[:crag_id]
        )

        if guide_book_paper_crag.save
          render json: guide_book_paper_detail, status: :ok
        else
          render json: { error: guide_book_paper_crag.errors }, status: :unprocessable_content
        end
      end

      def remove_crag
        guide_book_paper_crag = @guide_book_paper.guide_book_paper_crags.find_by crag_id: crag_params[:crag_id]
        return head :not_found if guide_book_paper_crag.nil?

        if guide_book_paper_crag.delete
          render json: guide_book_paper_detail, status: :ok
        else
          render json: { error: guide_book_paper_crag.errors }, status: :unprocessable_content
        end
      end

      def add_cover
        return unless verify_file cover_params[:cover], :image

        params[:guide_book_paper][:cover] = convert_image_on_params %i[guide_book_paper cover]
        if @guide_book_paper.update(cover_params)
          render json: guide_book_paper_detail, status: :ok
        else
          render json: { error: @guide_book_paper.errors }, status: :unprocessable_content
        end
      end

      def remove_cover
        @guide_book_paper.cover.purge if @guide_book_paper.cover.attached?
        render json: guide_book_paper_detail, status: :ok
      end

      def around
        minimalistic_geo_json = params.fetch(:minimalistic_geo_json, false) != false
        lat = params[:lat]
        lng = params[:lng]
        dist = params.fetch(:dist, "20").to_i
        dist = 100 if dist > 100
        crag_ids = Crag.geo_search(lat, lng, dist).pluck(:id).to_set
        guide_ids = GuideBookPaperCrag.where(crag_id: crag_ids).distinct.pluck(:guide_book_paper_id)
        guide_book_papers = GuideBookPaper.includes(cover_attachment: :blob, crags: crag_list_associations).where(id: guide_ids)

        guides = guide_book_papers.map do |guide|
          crags_in_area, crags_out_of_area = guide.crags.partition { |crag| crag_ids.include?(crag.id) }
          {
            guide: flat_guide(guide),
            geo_json: guide.crags_to_geo_json(minimalistic: minimalistic_geo_json),
            crags_in_area: crags_in_area.map { |crag| flat_crag(crag) },
            crags_out_of_area: crags_out_of_area.map { |crag| flat_crag(crag) }
          }
        end

        render json: guides, status: :ok
      end

      private

      def guide_book_paper_detail
        serializer(
          GuideBookPaperSerializer,
          @guide_book_paper,
          { include: [ :user ], params: { with_details: [ :GuideBookPaper ], include_attachments: { GuideBookPaper: %i[cover] } } }
        )
      end

      # For the answers that group guide books and crags, and so are not a list of records
      def flat_guide(guide)
        GuideBookPaperSerializer.new(guide, params: guide_book_paper_list_params).flat_hash
      end

      def flat_crag(crag)
        CragSerializer.new(crag, params: crag_list_params).flat_hash
      end

      def set_guide_book_paper
        @guide_book_paper = GuideBookPaper.find params[:id]
      end

      def guide_book_params
        params.require(:guide_book_paper).permit(
          :name,
          :author,
          :editor,
          :publication_year,
          :price_cents,
          :ean,
          :number_of_page,
          :vc_reference,
          :weight,
          :funding_status
        )
      end

      def crag_params
        params.require(:guide_book_paper).permit(
          :crag_id
        )
      end

      def cover_params
        params.require(:guide_book_paper).permit(
          :cover
        )
      end
    end
  end
end
