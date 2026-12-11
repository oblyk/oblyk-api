# frozen_string_literal: true

require "test_helper"

class EmbeddedSprayWallHoldSerializerTest < ActiveSupport::TestCase
  setup do
    @spray_wall_hold = spray_wall_holds(:hold_one)
    @serialization = JSON.parse(Embedded::SprayWallHoldSerializer.new(@spray_wall_hold).serializable_hash.to_json)
  end

  test "It contains the basic attributes" do
    attributes = @serialization["data"]["attributes"]

    assert_equal @spray_wall_hold.id, attributes["id"]
    assert_equal @spray_wall_hold.cx, attributes["cx"]
    assert_equal @spray_wall_hold.cy, attributes["cy"]
    assert_equal @spray_wall_hold.active, attributes["active"]
  end

  test "It does not expose detection data" do
    attributes = @serialization["data"]["attributes"]

    assert_not attributes.key?("source")
    assert_not attributes.key?("confidence")
  end
end
