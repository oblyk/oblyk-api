# frozen_string_literal: true

require "test_helper"

class CorsTest < ActionDispatch::IntegrationTest
  PRIVATE_PATH = "/api/v1/gyms"
  PUBLIC_PATH = "/api/v1/public/crags"

  test "should accept any port of localhost" do
    %w[http://localhost http://localhost:4500 http://localhost:51234].each do |origin|
      preflight(PRIVATE_PATH, origin)

      assert_equal origin, response.headers["access-control-allow-origin"], origin
      assert_equal "true", response.headers["access-control-allow-credentials"]
    end
  end

  test "should refuse origins that look like localhost" do
    %w[http://localhost.example.com http://localhost:4500.example.com http://example.com/http://localhost https://example.com].each do |origin|
      preflight(PRIVATE_PATH, origin)

      assert_nil response.headers["access-control-allow-origin"], origin
    end
  end

  test "should refuse localhost in production, except on public endpoints" do
    cors = production_cors

    assert_nil allowed_origin(cors, PRIVATE_PATH, "http://localhost:4500")
    assert_equal "https://oblyk.org", allowed_origin(cors, PRIVATE_PATH, "https://oblyk.org")
    assert_equal "*", allowed_origin(cors, PUBLIC_PATH, "http://localhost:4500")
  end

  private

  def preflight(path, origin)
    options path, headers: { "Origin" => origin, "Access-Control-Request-Method" => "GET" }
  end

  # Load the initializer as in production, without changing the middlewares of the application
  def production_cors
    configuration = nil
    middleware = Object.new
    middleware.define_singleton_method(:insert_before) { |_index, _class, &block| configuration = block }

    Rails.env.stub(:local?, false) do
      Rails.application.config.stub(:middleware, middleware) do
        load Rails.root.join("config/initializers/cors.rb")
      end
    end

    Rack::Cors.new(->(_env) { [ 200, {}, [] ] }, &configuration)
  end

  def allowed_origin(cors, path, origin)
    env = Rack::MockRequest.env_for(path, method: "OPTIONS", "HTTP_ORIGIN" => origin, "HTTP_ACCESS_CONTROL_REQUEST_METHOD" => "GET")
    cors.call(env)[1]["access-control-allow-origin"]
  end
end
