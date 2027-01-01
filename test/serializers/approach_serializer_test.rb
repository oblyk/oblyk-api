# frozen_string_literal: true

require "test_helper"

class ApproachSerializerTest < ActiveSupport::TestCase
  setup do
    @approach = approaches(:approach_one)
    @approach.path_metadata = [ { "elevation" => 700, "cumulative_time" => 0 }, { "elevation" => 850, "cumulative_time" => 12 } ]
    @serialization = JSON.parse(ApproachSerializer.new(@approach).serializable_hash.to_json)
    @attributes = @serialization["data"]["attributes"]
  end

  test "It contains the basic attributes" do
    %w[id app_path description approach_type polyline length from_park].each do |attribute|
      assert_equal @approach.public_send(attribute), @attributes[attribute]
    end
    assert_equal 12, @attributes["walking_time"]
    assert_equal @approach.created_at.as_json, @attributes["history"]["created_at"]
  end

  test "It contains the elevation" do
    assert_equal({ "start" => 700, "end" => 850, "positive_drop" => 150, "negative_drop" => 0 }, @attributes["elevation"])
  end

  test "It contains relationships" do
    assert_equal @approach.crag_id.to_s, @serialization["data"]["relationships"]["crag"]["data"]["id"]
    assert_equal @approach.user_id.to_s, @serialization["data"]["relationships"]["user"]["data"]["id"]
  end
end
