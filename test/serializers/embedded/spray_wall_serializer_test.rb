# frozen_string_literal: true

require "test_helper"

class EmbeddedSprayWallSerializerTest < ActiveSupport::TestCase
  setup do
    @spray_wall = spray_walls(:my_spray_wall)
    @serializer = Embedded::SprayWallSerializer.new(@spray_wall, { include: %i[spray_wall_holds gym_sector gym] })
    @serialization = JSON.parse(@serializer.serializable_hash.to_json)
  end

  test "It contains the basic attributes" do
    attributes = @serialization["data"]["attributes"]

    assert_equal @spray_wall.id, attributes["id"]
    assert_equal @spray_wall.name, attributes["name"]
    assert_equal @spray_wall.title, attributes["title"]
    assert_equal @spray_wall.gym_id, attributes["gym_id"]
    assert_equal @spray_wall.picture_width, attributes["picture_width"]
    assert_equal @spray_wall.picture_height, attributes["picture_height"]
    assert_equal @spray_wall.app_path, attributes["app_path"]
  end

  test "It does not expose admin attributes" do
    attributes = @serialization["data"]["attributes"]

    assert_not attributes.key?("admin_app_path")
    assert_not attributes.key?("draft")
  end

  test "It contains the archived state" do
    attributes = @serialization["data"]["attributes"]

    assert attributes.key?("archived_at")
    assert_nil attributes["archived_at"]
  end

  test "It includes holds, gym sector and gym" do
    types = @serialization["included"].pluck("type")

    assert_includes types, "spray_wall_hold"
    assert_includes types, "gym_sector"
    assert_includes types, "gym"
  end

  test "It returns picture attachment" do
    assert_equal @spray_wall.attachment_object(@spray_wall.picture), Embedded::SprayWallSerializer.picture_attachment(@spray_wall)
    assert_equal @spray_wall.attachment_object(@spray_wall.picture), Embedded::SprayWallSerializer.avatar_attachment(@spray_wall)
  end
end
