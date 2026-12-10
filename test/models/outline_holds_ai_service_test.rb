# frozen_string_literal: true

require "test_helper"

class OutlineHoldsAiServiceTest < ActiveSupport::TestCase
  setup do
    @service = outline_holds_ai_services(:roboflow_service)
  end

  test "fixtures are valid" do
    assert_predicate @service, :valid?
    assert_predicate outline_holds_ai_services(:roboflow_tiled_service), :valid?
  end

  test "invalid with an unknown service class" do
    @service.service_class = "Kernel"

    assert_not @service.valid?
    assert_includes @service.errors.details[:service_class], { error: :inclusion, value: "Kernel" }
  end

  test "service returns a roboflow client with the api key and end point" do
    client = @service.service

    assert_instance_of RoboflowApi, client
    assert_equal "test-roboflow-api-key", client.api_key
    assert_equal "https://serverless.roboflow.com/test-workflow", client.end_point
  end

  test "service returns a tiled roboflow client" do
    client = outline_holds_ai_services(:roboflow_tiled_service).service

    assert_instance_of RoboflowTiledApi, client
    assert_equal "test-roboflow-api-key", client.api_key
  end

  test "service is nil for an unknown service class" do
    @service.service_class = "Kernel"

    assert_nil @service.service
  end
end
