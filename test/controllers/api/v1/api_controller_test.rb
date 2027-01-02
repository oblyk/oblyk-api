# frozen_string_literal: true

require "test_helper"

module Api
  module V1
    class ApiControllerTest < ActionDispatch::IntegrationTest
      setup do
        @user = users(:normal_user)
        @headers = api_access_token_headers
      end

      test "public request without authorization does not set current user id" do
        user_ids = get_crags_and_track_current_user_id(@headers)

        assert_response :success
        assert_empty user_ids
      end

      test "valid authorization sets current user id" do
        headers = @headers.merge("Authorization" => generate_token(@user))

        user_ids = get_crags_and_track_current_user_id(headers)

        assert_response :success
        assert_equal [ @user.id ], user_ids.uniq
      end

      test "expired authorization leaves public request anonymous" do
        token = JwtToken::Token.generate({ "id" => @user.id }, Time.now.to_i - 60)
        headers = @headers.merge("Authorization" => token)

        user_ids = get_crags_and_track_current_user_id(headers)

        assert_response :success
        assert_empty user_ids
      end

      test "authorization without a token leaves public request anonymous" do
        headers = @headers.merge("Authorization" => "Bearer")

        user_ids = get_crags_and_track_current_user_id(headers)

        assert_response :success
        assert_empty user_ids
      end

      test "authorization signed with another secret leaves public request anonymous" do
        token = JWT.encode({ data: { id: @user.id }, exp: Time.now.to_i + 60 }, "invalid-secret")
        headers = @headers.merge("Authorization" => "Bearer #{token}")

        user_ids = get_crags_and_track_current_user_id(headers)

        assert_response :success
        assert_empty user_ids
      end

      test "missing or unknown api key is unauthorized" do
        [ {}, { "HttpApiAccessToken" => "" }, { "HttpApiAccessToken" => "unknown" } ].each do |headers|
          get api_v1_crags_url, headers: headers

          assert_response :unauthorized
          assert_equal "invalid_api_key", response.parsed_body["code_error"]
        end
      end

      test "a database failure is not reported as an invalid api key" do
        Organization.stub(:from_access_token, ->(_token) { raise ActiveRecord::ConnectionNotEstablished }) do
          assert_raises(ActiveRecord::ConnectionNotEstablished) { get api_v1_crags_url, headers: @headers }
        end
      end

      test "third party can only read public endpoints" do
        third_party = api_access_token_headers(organization: :public_orga)
        session = api_headers(user: :super_admin_user, organization: :public_orga)
        crag = crags(:rocher_des_aures)

        with_internal_organizations(organizations(:oblyk_orga)) do
          get api_v1_crag_url(crag), headers: third_party

          assert_response :success

          post advanced_search_api_v1_crags_url, headers: third_party, as: :json

          assert_response :success

          get api_v1_gyms_url, headers: third_party

          assert_response :forbidden

          assert_no_difference("Crag.count") { delete api_v1_crag_url(crag), headers: session }

          assert_response :forbidden
        end
      end

      test "pagination and distance params that are not single values are a bad request" do
        {
          "page" => [ "page[size]=500", "page[]=1" ],
          "per_page" => [ "per_page[x]=1" ],
          "page_limit" => [ "page_limit[x]=1" ],
          "distance" => [ "distance[x]=1", "distance[]=1" ],
          "dist" => [ "dist[x]=1" ]
        }.each do |param, queries|
          queries.each do |query|
            get "#{api_v1_crags_path}?#{query}", headers: @headers

            assert_response :bad_request
            assert_equal "invalid_parameter", response.parsed_body["code_error"]
            assert_includes response.parsed_body["error"], "`#{param}`"
          end
        end
      end

      test "pagination and distance params of a json body can be numbers" do
        post advanced_search_api_v1_crags_url, params: { page: 1, per_page: 10, distance: 12.5 }, headers: @headers, as: :json

        assert_response :success

        post advanced_search_api_v1_crags_url, params: { page: { size: 10 } }, headers: @headers, as: :json

        assert_response :bad_request
      end

      test "api key is checked before single value params" do
        get "#{api_v1_crags_path}?page[size]=500"

        assert_response :unauthorized
      end

      test "internal organization can use the whole api" do
        with_internal_organizations(organizations(:oblyk_orga)) do
          get api_v1_gyms_url, headers: @headers

          assert_response :success
        end
      end

      test "nobody is restricted when internal organizations are not configured" do
        get api_v1_gyms_url, headers: api_access_token_headers(organization: :public_orga)

        assert_response :success
      end

      private

      def get_crags_and_track_current_user_id(headers)
        user_ids = []
        Current.stub(:user_id=, ->(user_id) { user_ids << user_id }) do
          get api_v1_crags_url, headers: headers
        end
        user_ids
      end
    end
  end
end
