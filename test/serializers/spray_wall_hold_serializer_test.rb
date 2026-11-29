# frozen_string_literal: true

require "test_helper"

class SprayWallHoldSerializerTest < ActiveSupport::TestCase
  setup do
    @hold = spray_wall_holds(:hold_three)
    @serialization = JSON.parse(SprayWallHoldSerializer.new(@hold).serializable_hash.to_json)
  end

  test "It contains the basic attributes" do
    attributes = @serialization["data"]["attributes"]

    assert_equal @hold.id, attributes["id"]
    assert_equal @hold.points, attributes["points"]
    %w[cx cy area min_x min_y max_x max_y confidence].each do |attribute|
      assert_in_delta @hold.send(attribute), attributes[attribute], 1e-9, attribute
    end
    assert attributes["active"]
    assert_equal "ai_segmentation", attributes["source"]
    assert_equal 1, attributes["spray_wall_route_holds_count"]
  end

  test "It contains spray_wall relationship" do
    assert_equal @hold.spray_wall_id.to_s, @serialization["data"]["relationships"]["spray_wall"]["data"]["id"]
  end
end
