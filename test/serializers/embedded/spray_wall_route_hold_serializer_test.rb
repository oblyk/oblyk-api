# frozen_string_literal: true

require "test_helper"

class EmbeddedSprayWallRouteHoldSerializerTest < ActiveSupport::TestCase
  setup do
    @route_hold = spray_wall_route_holds(:route_one_start)
    @serialization = JSON.parse(Embedded::SprayWallRouteHoldSerializer.new(@route_hold).serializable_hash.to_json)
  end

  test "It contains the basic attributes" do
    attributes = @serialization["data"]["attributes"]

    assert_equal @route_hold.id, attributes["id"]
    assert_equal @route_hold.spray_wall_hold_id, attributes["spray_wall_hold_id"]
    assert_equal @route_hold.hold_type, attributes["hold_type"]
    assert_equal @route_hold.hold_usage, attributes["hold_usage"]
  end

  test "It has a spray wall hold relationship" do
    assert_equal @route_hold.spray_wall_hold_id.to_s, @serialization["data"]["relationships"]["spray_wall_hold"]["data"]["id"]
  end
end
