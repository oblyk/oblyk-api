# frozen_string_literal: true

require "test_helper"

class AscentSprayWallRouteSerializerTest < ActiveSupport::TestCase
  setup do
    @ascent = ascent_spray_wall_routes(:spray_wall_ascent_one) # normal_user
  end

  def serialize(params = {})
    JSON.parse(AscentSprayWallRouteSerializer.new(@ascent, params: params).serializable_hash.to_json)["data"]
  end

  test "It contains the basic attributes" do
    attributes = serialize["attributes"]

    assert_equal @ascent.id, attributes["id"]
    assert_equal "AscentSprayWallRoute", attributes["type"]
    assert_equal "sent", attributes["ascent_status"]
    assert_equal @ascent.user_id, attributes["user_id"]
    assert_equal @ascent.spray_wall_route_id, attributes["spray_wall_route_id"]
    assert_equal @ascent.gym_id, attributes["gym_id"]
    assert_equal 0, attributes["gym_grade_level"]
    assert_equal 1, attributes["gym_grade_level_length"]
    assert_equal "#ffff00", attributes["gym_grade_level_color"]
    assert_equal @ascent.released_at.as_json, attributes["released_at"]
    assert_equal @ascent.created_at.as_json, attributes["history"]["created_at"]
    assert_equal @ascent.updated_at.as_json, attributes["history"]["updated_at"]
  end

  test "It contains relationships" do
    relationships = serialize["relationships"]

    assert_equal @ascent.user_id.to_s, relationships["user"]["data"]["id"]
    assert_equal @ascent.gym_id.to_s, relationships["gym"]["data"]["id"]
    assert_equal @ascent.spray_wall_route_id.to_s, relationships["spray_wall_route"]["data"]["id"]
  end

  test "ascent_comment is nil without public comment" do
    assert_nil serialize["attributes"]["ascent_comment"]
  end

  test "ascent_comment contains public comment" do
    @ascent.update!(comment: "Super bloc")
    @ascent.commentary_public!

    ascent_comment = serialize["attributes"]["ascent_comment"]

    assert_equal "Super bloc", ascent_comment["body"]
    assert_equal @ascent.ascent_comment.id, ascent_comment["id"]
  end

  test "public comment is visible by everyone" do
    @ascent.update!(comment: "Visible", private_comment: false)

    assert_equal "Visible", serialize["attributes"]["comment"]
  end

  test "private comment is visible by its author only" do
    @ascent.update!(comment: "Secret", private_comment: true)

    assert_equal "Secret", serialize(current_user: users(:normal_user))["attributes"]["comment"]
    assert_nil serialize(current_user: users(:other_user))["attributes"]["comment"]
    assert_nil serialize["attributes"]["comment"]
  end
end
