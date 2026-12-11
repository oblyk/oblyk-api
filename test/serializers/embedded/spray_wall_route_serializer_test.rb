# frozen_string_literal: true

require "test_helper"

class EmbeddedSprayWallRouteSerializerTest < ActiveSupport::TestCase
  setup do
    @spray_wall_route = spray_wall_routes(:route_two)
    @serializer = Embedded::SprayWallRouteSerializer.new(
      @spray_wall_route,
      { include: [ :spray_wall_route_holds, "spray_wall_route_holds.spray_wall_hold", :user ] }
    )
    @serialization = JSON.parse(@serializer.serializable_hash.to_json)
  end

  test "It contains the basic attributes" do
    attributes = @serialization["data"]["attributes"]

    assert_equal @spray_wall_route.id, attributes["id"]
    assert_equal @spray_wall_route.name, attributes["name"]
    assert_equal @spray_wall_route.grade_text, attributes["grade_text"]
    assert_equal @spray_wall_route.grade_text, attributes["grade_to_s"]
    assert_equal @spray_wall_route.spray_wall_id, attributes["spray_wall_id"]
    assert_equal @spray_wall_route.user_id, attributes["user_id"]
    assert_equal @spray_wall_route.user.full_name, attributes["user_name"]
    assert_equal 0, attributes["inactive_holds_count"]
  end

  test "It includes the author" do
    user = @serialization["included"].find { |item| item["type"] == "user" }

    assert_equal @spray_wall_route.user_id.to_s, user["id"]
    assert_equal @spray_wall_route.user_id.to_s, @serialization["data"]["relationships"]["user"]["data"]["id"]
  end

  test "It does not expose user specific data" do
    assert_not @serialization["data"]["attributes"].key?("current_user")
    assert_not @serialization["data"]["relationships"].key?("my_ascents")
  end

  test "It includes route holds with their hold" do
    route_hold = @serialization["included"].find { |item| item["type"] == "spray_wall_route_hold" }
    hold = @serialization["included"].find { |item| item["type"] == "spray_wall_hold" }

    assert_equal spray_wall_route_holds(:route_two_middle).id.to_s, route_hold["id"]
    assert_equal spray_wall_holds(:hold_three).id, route_hold["attributes"]["spray_wall_hold_id"]
    assert_equal spray_wall_holds(:hold_three).id.to_s, hold["id"]
  end
end
