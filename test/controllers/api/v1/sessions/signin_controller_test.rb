# frozen_string_literal: true

require "test_helper"

module Api
  module V1
    module Sessions
      class SigninControllerTest < ActionDispatch::IntegrationTest
        setup do
          @user = users(:normal_user)
          @headers = api_access_token_headers
        end

        test "should sign in with correct credentials" do
          post api_v1_sessions_sign_in_url,
               params: { email: @user.email, password: "JeanJack@1234" },
               headers: @headers,
               as: :json

          assert_response :created
          json_response = response.parsed_body

          assert_not_nil json_response["token"]
          assert_not_nil json_response["refresh_token"]
        end

        test "should not sign in with incorrect password" do
          post api_v1_sessions_sign_in_url,
               params: { email: @user.email, password: "wrong_password" },
               headers: @headers,
               as: :json

          assert_response :unprocessable_content
          json_response = response.parsed_body

          assert_equal [ "email_or_password_suite_not_find" ], json_response["error"]["base"]
        end

        test "should not sign in with non-existent email" do
          post api_v1_sessions_sign_in_url,
               params: { email: "nonexistent@mail.com", password: "password" },
               headers: @headers,
               as: :json

          assert_response :unprocessable_content
        end

        test "should limit sign in attempts by email" do
          with_rate_limit_store do
            10.times { sign_in_with(@user.email) }

            assert_response :unprocessable_content

            sign_in_with(" #{@user.email.upcase} ")

            assert_response :too_many_requests
            assert_equal "too_many_requests", response.parsed_body["code_error"]

            sign_in_with("another@mail.com")

            assert_response :unprocessable_content

            travel 4.minutes do
              sign_in_with(@user.email)

              assert_response :unprocessable_content
            end
          end
        end

        test "should limit sign in attempts by ip" do
          with_rate_limit_store do
            100.times { |index| sign_in_with("unknown-#{index}@mail.com") }

            assert_response :unprocessable_content

            sign_in_with("one-more@mail.com")

            assert_response :too_many_requests
          end
        end

        test "should return no content on destroy" do
          delete api_v1_sessions_sign_in_url,
                 headers: @headers,
                 as: :json

          assert_response :no_content
        end

        private

        def sign_in_with(email)
          post api_v1_sessions_sign_in_url,
               params: { email: email, password: "wrong_password" },
               headers: @headers,
               as: :json
        end
      end
    end
  end
end
