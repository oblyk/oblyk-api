# frozen_string_literal: true

require "test_helper"

module Api
  module V1
    module Sessions
      class SignupControllerTest < ActionDispatch::IntegrationTest
        setup do
          @headers = api_access_token_headers
          @user_params = {
            email: "newuser@mail.com",
            first_name: "New",
            last_name: "User",
            password: "Password@123",
            password_confirmation: "Password@123"
          }
        end

        test "should sign up with valid params" do
          assert_difference "User.count", 1 do
            post api_v1_sessions_sign_up_url,
                 params: @user_params,
                 headers: @headers,
                 as: :json
          end

          assert_response :created
          json_response = response.parsed_body

          assert_not_nil json_response["token"]
          assert_not_nil json_response["refresh_token"]
        end

        test "should sign up with a language" do
          post api_v1_sessions_sign_up_url,
               params: @user_params.merge(language: "en"),
               headers: @headers,
               as: :json

          assert_response :created
          assert_equal "en", User.find_by(email: @user_params[:email]).language
        end

        test "should not sign up with an unknown language" do
          assert_no_difference "User.count" do
            post api_v1_sessions_sign_up_url,
                 params: @user_params.merge(language: "xx"),
                 headers: @headers,
                 as: :json
          end

          assert_response :unprocessable_content
        end

        test "should sign up and subscribe to newsletter" do
          assert_difference [ "User.count", "Subscribe.count" ], 1 do
            post api_v1_sessions_sign_up_url,
                 params: @user_params.merge(newsletter_subscribe: true),
                 headers: @headers,
                 as: :json
          end

          assert_response :created
        end

        test "should not sign up with invalid params" do
          assert_no_difference "User.count" do
            post api_v1_sessions_sign_up_url,
                 params: @user_params.merge(email: "invalid-email"),
                 headers: @headers,
                 as: :json
          end

          assert_response :unprocessable_content
          json_response = response.parsed_body

          assert_not_nil json_response["error"]
        end

        test "should limit sign up attempts by ip" do
          sign_up = lambda do |params, ip|
            post api_v1_sessions_sign_up_url, params: params, headers: @headers, env: { "REMOTE_ADDR" => ip }, as: :json
          end

          with_rate_limit_store do
            50.times { sign_up.call(@user_params.merge(email: "invalid-email"), "1.2.3.4") }

            assert_response :unprocessable_content

            assert_no_difference "User.count" do
              sign_up.call(@user_params, "1.2.3.4")
            end

            assert_response :too_many_requests
            assert_equal "too_many_requests", response.parsed_body["code_error"]

            sign_up.call(@user_params, "5.6.7.8")

            assert_response :created
          end
        end

        test "should not sign up if email already taken" do
          existing_user = users(:normal_user)
          assert_no_difference "User.count" do
            post api_v1_sessions_sign_up_url,
                 params: @user_params.merge(email: existing_user.email),
                 headers: @headers,
                 as: :json
          end

          assert_response :unprocessable_content
        end
      end
    end
  end
end
