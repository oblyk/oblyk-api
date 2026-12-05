# frozen_string_literal: true

require "test_helper"

class SprayWallRouteSerializerTest < ActiveSupport::TestCase
  setup do
    @route_one = spray_wall_routes(:route_one) # normal_user, 1 ascension
    @route_two = spray_wall_routes(:route_two) # other_user, sans ascension
  end

  def serialize(route, options = {})
    JSON.parse(SprayWallRouteSerializer.new(route, options).serializable_hash.to_json)
  end

  test "It contains the basic attributes" do
    attributes = serialize(@route_two)["data"]["attributes"]

    assert_equal @route_two.id, attributes["id"]
    assert_equal "Le gros bloc", attributes["name"]
    assert_equal @route_two.app_path, attributes["app_path"]
    assert_equal %w[dynamic], attributes["styles"]
    assert_equal "6b", attributes["grade_text"]
    assert_equal "6b", attributes["grade_to_s"]
    assert_equal @route_two.grade_value, attributes["grade_value"]
    assert_equal @route_two.grade_color, attributes["grade_color"]
    assert attributes["circus"]
    assert_equal 1, attributes["spray_wall_holds_count"]
    assert_equal 0, attributes["inactive_holds_count"]
    assert_equal @route_two.created_at.as_json, attributes["created_at"]
  end

  test "It contains level attributes" do
    attributes = serialize(@route_one)["data"]["attributes"]

    assert_equal 0, attributes["level_index"]
    assert_equal 1, attributes["level_length"]
    assert_equal "#ffff00", attributes["level_color"]
    assert attributes["authorize_little_foot_holds"]
    assert_not attributes["authorize_volume_foot_holds"]
    assert_nil attributes["grade_color"]
  end

  test "It contains relationships" do
    relationships = serialize(@route_one)["data"]["relationships"]

    assert_equal @route_one.spray_wall_id.to_s, relationships["spray_wall"]["data"]["id"]
    assert_equal @route_one.user_id.to_s, relationships["user"]["data"]["id"]
  end

  test "route without parent has no parent relationship" do
    data = serialize(@route_one)["data"]

    assert_nil data["attributes"]["spray_wall_route_parent_id"]
    assert_nil data["relationships"]["spray_wall_route_parent"]["data"]
    assert_equal 0, data["attributes"]["spray_wall_route_variants_count"]
  end

  test "variant exposes its parent and parent exposes its variants count" do
    variant = SprayWallRoute.create!(spray_wall: @route_one.spray_wall, user: users(:other_user), name: "Variante", spray_wall_route_parent: @route_one)
    data = serialize(variant)["data"]

    assert_equal @route_one.id, data["attributes"]["spray_wall_route_parent_id"]
    assert_equal({ "id" => @route_one.id.to_s, "type" => "spray_wall_route" }, data["relationships"]["spray_wall_route_parent"]["data"])
    assert_equal 1, serialize(@route_one.reload)["data"]["attributes"]["spray_wall_route_variants_count"]
  end

  test "route holds and ascents can be included" do
    Current.user_id = users(:normal_user).id
    included = serialize(@route_one, include: %i[spray_wall_route_holds spray_wall_route_holds.spray_wall_hold my_ascents])["included"]

    assert_equal 2, included.count { |item| item["type"] == "spray_wall_route_hold" }
    assert_equal 2, included.count { |item| item["type"] == "spray_wall_hold" }
    assert_equal [ ascent_spray_wall_routes(:spray_wall_ascent_one).id.to_s ],
                 included.select { |item| item["type"] == "ascent_spray_wall_route" }.pluck("id")
  ensure
    Current.reset
  end

  test "current_user without user" do
    current_user = serialize(@route_two, params: {})["data"]["attributes"]["current_user"]

    assert_equal({ "is_author" => false, "can_be_edit" => false, "can_edit_details" => false, "can_be_destroy" => false }, current_user)
  end

  test "current_user for author of a route without ascents" do
    current_user = serialize(@route_two, params: { current_user: users(:other_user) })["data"]["attributes"]["current_user"]

    assert_equal({ "is_author" => true, "can_be_edit" => true, "can_edit_details" => true, "can_be_destroy" => true }, current_user)
  end

  test "current_user for author of a route with only his own ascents" do
    current_user = serialize(@route_one, params: { current_user: users(:normal_user) })["data"]["attributes"]["current_user"]

    assert_equal({ "is_author" => true, "can_be_edit" => true, "can_edit_details" => true, "can_be_destroy" => true }, current_user)
  end

  test "current_user for author of a route with projects of other users" do
    AscentSprayWallRoute.create!(spray_wall_route: @route_one, user: users(:other_user), ascent_status: "project", released_at: Date.current)

    current_user = serialize(@route_one, params: { current_user: users(:normal_user) })["data"]["attributes"]["current_user"]

    assert_equal({ "is_author" => true, "can_be_edit" => true, "can_edit_details" => true, "can_be_destroy" => false }, current_user)
  end

  test "current_user for author of a route with sent ascents of other users" do
    AscentSprayWallRoute.create!(spray_wall_route: @route_one, user: users(:other_user), ascent_status: "sent", released_at: Date.current)

    current_user = serialize(@route_one, params: { current_user: users(:normal_user) })["data"]["attributes"]["current_user"]

    assert_equal({ "is_author" => true, "can_be_edit" => false, "can_edit_details" => true, "can_be_destroy" => false }, current_user)
  end

  test "current_user uses preloaded route ids with other users ascents" do
    params = {
      current_user: users(:normal_user),
      route_ids_with_other_users_ascents: Set[@route_one.id],
      route_ids_with_other_users_sent_ascents: Set[@route_one.id]
    }

    @route_one.stub(:other_users_ascents?, -> { raise "other_users_ascents? must not be called" }) do
      @route_one.stub(:other_users_sent_ascents?, -> { raise "other_users_sent_ascents? must not be called" }) do
        current_user = SprayWallRouteSerializer.new(@route_one, params: params).serializable_hash[:data][:attributes][:current_user]

        assert_not current_user[:can_be_destroy]
        assert_not current_user[:can_be_edit]
      end
    end
  end

  test "current_user for another user" do
    current_user = serialize(@route_two, params: { current_user: users(:normal_user) })["data"]["attributes"]["current_user"]

    assert_not current_user["is_author"]
    assert_not current_user["can_be_edit"]
    assert_not current_user["can_edit_details"]
  end
end
