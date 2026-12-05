# frozen_string_literal: true

require "test_helper"

class SprayWallRouteHoldSerializerTest < ActiveSupport::TestCase
  setup do
    @route_hold = spray_wall_route_holds(:route_one_start)
    @serialization = JSON.parse(SprayWallRouteHoldSerializer.new(@route_hold).serializable_hash.to_json)
  end

  test "It contains the basic attributes" do
    attributes = @serialization["data"]["attributes"]

    assert_equal @route_hold.id, attributes["id"]
    assert_equal "start", attributes["hold_type"]
    assert_equal "hand", attributes["hold_usage"]
    assert_nil attributes["hold_rule"]
    assert_nil attributes["number"]
  end

  test "It contains relationships" do
    relationships = @serialization["data"]["relationships"]

    assert_equal @route_hold.spray_wall_route_id.to_s, relationships["spray_wall_route"]["data"]["id"]
    assert_equal @route_hold.spray_wall_hold_id.to_s, relationships["spray_wall_hold"]["data"]["id"]
  end
end
