# frozen_string_literal: true

require "test_helper"
require "support/query_count_helper"

module Api
  module V1
    class WordsControllerTest < ActionDispatch::IntegrationTest
      include QueryCountHelper

      setup do
        @word = words(:with_fingers)
        @api_headers = api_headers
        @api_access_token_headers = api_access_token_headers
      end

      test "index should not run a query per word" do
        assert_constant_query_count(-> { get api_v1_words_url, headers: @api_access_token_headers }) do
          Word.create!(name: "Bac", definition: "Une grosse prise", user: users(:other_user))
          Word.create!(name: "Dalle", definition: "Un mur incliné", user: users(:super_admin_user))
        end
      end

      test "should get index" do
        get api_v1_words_url, headers: @api_access_token_headers, as: :json

        assert_response :success
        json_response = response.parsed_body

        assert_equal "jsonapi.org", json_response["json_type"]
        assert_equal Word.pluck(:id), json_response["data"].map { |word| word["attributes"]["id"] }
        assert_not json_response["data"].first["attributes"].key?("versions_count")
        assert_equal(
          { "current_page" => 1, "total_pages" => 1, "total_count" => Word.count, "next_page" => nil, "prev_page" => nil },
          json_response["meta"]
        )
      end

      test "should search words" do
        with_meilisearch do
          @word.index!
          get search_api_v1_words_url(query: "doigts"), headers: @api_headers, as: :json
        end

        assert_response :success
        json_response = response.parsed_body

        assert(json_response["data"].any? { |w| w["attributes"]["name"] == @word.name })
      end

      test "should show word" do
        user = users(:normal_user)
        @word.update!(user: user)
        get api_v1_word_url(@word), headers: @api_access_token_headers, as: :json

        assert_response :success
        json_response = response.parsed_body

        assert_equal "jsonapi.org", json_response["json_type"]
        assert_equal "word", json_response["data"]["type"]
        assert_equal @word.name, json_response["data"]["attributes"]["name"]
        assert_equal 0, json_response["data"]["attributes"]["versions_count"]
        assert_equal user.uuid, json_response["included"].first["attributes"]["uuid"]
      end

      test "should get word versions" do
        get versions_api_v1_word_url(@word), headers: @api_headers, as: :json

        assert_response :success
      end

      test "should create word when logged in" do
        assert_difference("Word.count") do
          post api_v1_words_url,
               params: { word: { name: "Nouvel mot", definition: "Une nouvelle définition" } },
               headers: @api_headers,
               as: :json
        end
        assert_response :success
        assert_equal "Nouvel mot", response.parsed_body["data"]["attributes"]["name"]
      end

      test "should return an error when I create it with invalid parameters" do
        post api_v1_words_url,
             params: { word: { name: "Nouvel mot", definition: nil } },
             headers: @api_headers,
             as: :json

        assert_response :unprocessable_content
        assert_not_empty response.parsed_body["error"]
      end

      test "should not create word when not logged in" do
        assert_no_difference("Word.count") do
          post api_v1_words_url,
               params: { word: { name: "Nouvel mot", definition: "Une nouvelle définition" } },
               headers: @api_access_token_headers,
               as: :json
        end
        assert_response :unauthorized
      end

      test "should update word when logged in" do
        patch api_v1_word_url(@word),
              params: { word: { name: "Nom modifié" } },
              headers: @api_headers,
              as: :json

        assert_response :success
        assert_equal "Nom modifié", response.parsed_body["data"]["attributes"]["name"]
        assert_equal "Nom modifié", @word.reload.name
      end

      test "should not update word when invalid parameters" do
        patch api_v1_word_url(@word),
              params: { word: { name: nil } },
              headers: @api_headers,
              as: :json

        assert_response :unprocessable_content
        assert_not_empty response.parsed_body["error"]
      end

      test "should not update word when not logged in" do
        patch api_v1_word_url(@word),
              params: { word: { name: "Nom modifié" } },
              headers: @api_access_token_headers,
              as: :json

        assert_response :unauthorized
      end

      test "should destroy word when super_admin" do
        assert_difference("Word.count", -1) do
          delete api_v1_word_url(@word),
                 headers: api_headers(user: :super_admin_user),
                 as: :json
        end
        assert_response :no_content
      end

      test "should not destroy word when not super_admin" do
        assert_no_difference("Word.count") do
          delete api_v1_word_url(@word),
                 headers: @api_headers,
                 as: :json
        end
        assert_response :forbidden
      end
    end
  end
end
