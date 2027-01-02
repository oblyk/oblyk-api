# frozen_string_literal: true

module Api
  module V1
    class ApiController < ApplicationController
      include SingleValueParams

      before_action :set_current_organization
      before_action :restrict_third_party_access
      before_action :verify_single_value_params
      before_action :set_current_user_id

      def user_for_paper_trail
        @current_user ? @current_user.id : "Public user"
      end

      private

      def serializer(serializer_class, resource, options = {})
        serializer = serializer_class.new(resource, options).serializable_hash
        serializer[:json_type] = "jsonapi.org"
        serializer
      end

      def photo_serializer(photo)
        serializer(
          PhotoSerializer,
          photo,
          { include: [ :user ], params: { with_illustrable: true, include_attachments: { Photo: %i[picture] } } }
        )
      end

      def photos_serializer(photos)
        photo_serializer(photos.includes(:user, illustrable: :crag, picture_attachment: :blob))
      end

      def crags_serializer(crags)
        serializer(CragSerializer, crags.includes(crag_list_associations), { params: crag_list_params })
      end

      # What a list of crags displays, to be preloaded
      def crag_list_associations
        [ :user_crag_declaration, { photo: { picture_attachment: :blob }, static_map_attachment: :blob, static_map_banner_attachment: :blob } ]
      end

      def crag_list_params
        { current_user: @current_user, include_attachments: { Crag: %i[cover static_map static_map_banner] } }
      end

      def areas_serializer(areas)
        serializer(AreaSerializer, areas.includes(photo: [ :illustrable, { picture_attachment: :blob } ]), { params: { with_photo: true } })
      end

      def area_detail_serializer(area)
        serializer(AreaSerializer, area, { include: [ :user ], params: { with_photo: true, with_details: [ :Area ] } })
      end

      def guide_book_papers_serializer(guide_book_papers)
        serializer(GuideBookPaperSerializer, guide_book_papers.includes(cover_attachment: :blob), { params: guide_book_paper_list_params })
      end

      def guide_book_paper_list_params
        { include_attachments: { GuideBookPaper: %i[cover] } }
      end

      def articles_serializer(articles)
        serializer(ArticleSerializer, articles.includes(cover_attachment: :blob), { params: { include_attachments: { Article: %i[cover] } } })
      end

      # Same keys as the searches
      def pagination_meta(records)
        {
          current_page: records.current_page,
          total_pages: records.total_pages,
          total_count: records.total_count,
          next_page: records.next_page,
          prev_page: records.prev_page
        }
      end

      # Number of items asked by the request, for the queries that are not limited by Kaminari
      def limit_param(key, default)
        (params[key].presence || default).to_i.clamp(1, Kaminari.config.max_per_page)
      end

      # Radius in km of a search around a point, limited so that it never returns the whole table
      def distance_param(key, default, max: 100)
        (params[key].presence || default).to_i.clamp(0, max)
      end

      # Set current organization by http api access token
      def set_current_organization
        Current.organization = Organization.from_access_token(request.headers["HttpApiAccessToken"])
        invalid_api_key unless Current.organization
      end

      # The key of a third party only gives access to the reading of /public
      def restrict_third_party_access
        return unless Current.organization.third_party?
        return if request.path.start_with?("/api/v1/public/") && public_reading?

        forbidden
      end

      def public_reading?
        request.get? || request.head?
      end

      # Extract login (/authorization) token
      def authorization_token
        request.headers["Authorization"].split.last
      end

      # Verify jwt and set current user, return 401 if json token is undecodable
      def verify_json_web_token
        data = JwtToken::Token.decode(authorization_token)["data"]
        @current_user ||= User.find data["id"]
        Current.user = @current_user
      rescue StandardError
        render json: { error: "Not Authorized" }, status: :unauthorized
      end

      # Return if current user is connected
      def login?
        data = JwtToken::Token.decode(authorization_token)["data"]
        @current_user ||= User.find data["id"]
        Current.user = @current_user
        Current.user_id = @current_user.id
        true
      rescue StandardError
        false
      end

      def set_current_user_id
        header = request.headers["Authorization"]
        return if header.blank?

        user_id = JwtToken::Token.decode(header.split.last).dig("data", "id")
        Current.user_id = user_id if user_id.present?
      end

      def invalid_api_key
        render json: {
          error: "Missing or invalid API key (HttpApiAccessToken header)",
          code_error: "invalid_api_key"
        }, status: :unauthorized
      end

      def forbidden
        render json: {
          error: "You are not allowed to do this operation",
          code_error: "not_allowed"
        }, status: :forbidden
      end

      # Response of `rate_limit` when the limit is exceeded
      def too_many_requests
        render json: {
          error: "Too many requests",
          code_error: "too_many_requests"
        }, status: :too_many_requests
      end

      # Identify a rate limit by the targeted account, so users sharing the same IP don't block each other
      def rate_limit_email
        params[:email].to_s.strip.downcase
      end

      # Return error unless active session
      def protected_by_session
        verify_json_web_token
        set_paper_trail_whodunnit
      end

      # Return error if current user is not a super admin
      def protected_by_super_admin
        protected_by_session
        forbidden unless @current_user.super_admin
      end
    end
  end
end
