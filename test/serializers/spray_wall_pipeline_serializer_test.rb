# frozen_string_literal: true

require "test_helper"

class SprayWallPipelineSerializerTest < ActiveSupport::TestCase
  setup do
    @pipeline = spray_wall_pipelines(:completed_pipeline)
  end

  def serialize(pipeline)
    JSON.parse(SprayWallPipelineSerializer.new(pipeline).serializable_hash.to_json)["data"]
  end

  test "It contains the basic attributes" do
    data = serialize(@pipeline)
    attributes = data["attributes"]

    assert_equal @pipeline.id, attributes["id"]
    assert_equal "roboflow", attributes["service"]
    assert_equal "completed", attributes["status"]
    assert_equal @pipeline.start_at.as_json, attributes["start_at"]
    assert_equal @pipeline.end_at.as_json, attributes["end_at"]
    assert_equal @pipeline.spray_wall_id.to_s, data["relationships"]["spray_wall"]["data"]["id"]
  end

  test "body is not exposed" do
    @pipeline.body = { "contours_json" => [] }

    assert_not serialize(@pipeline)["attributes"].key?("body")
  end

  test "running reflects pipeline status" do
    assert_not serialize(@pipeline)["attributes"]["running"]
    assert serialize(spray_wall_pipelines(:initialised_pipeline))["attributes"]["running"]
  end
end
