# frozen_string_literal: true

require "test_helper"

class SprayWallSerializerTest < ActiveSupport::TestCase
  setup do
    @spray_wall = spray_walls(:my_spray_wall)
  end

  def serialize(options = {})
    JSON.parse(SprayWallSerializer.new(@spray_wall, options).serializable_hash.to_json)
  end

  test "It contains the basic attributes" do
    attributes = serialize["data"]["attributes"]

    assert_equal @spray_wall.id, attributes["id"]
    assert_equal @spray_wall.name, attributes["name"]
    assert_equal @spray_wall.title, attributes["title"]
    assert_equal @spray_wall.number, attributes["number"]
    assert_equal @spray_wall.draft, attributes["draft"]
    assert_equal @spray_wall.opened_at.as_json, attributes["opened_at"]
    assert_equal @spray_wall.gym_sector_id, attributes["gym_sector_id"]
    assert_equal @spray_wall.picture_height, attributes["picture_height"]
    assert_equal @spray_wall.picture_width, attributes["picture_width"]
    assert_nil attributes["archived_at"]
    assert_equal @spray_wall.app_path, attributes["app_path"]
    assert_equal @spray_wall.admin_app_path, attributes["admin_app_path"]
    assert_equal 3, attributes["spray_wall_holds_count"]
    assert_equal 2, attributes["spray_wall_routes_count"]
  end

  test "It contains relationships" do
    relationships = serialize["data"]["relationships"]

    assert_equal @spray_wall.gym_id.to_s, relationships["gym"]["data"]["id"]
    assert_equal @spray_wall.gym_sector_id.to_s, relationships["gym_sector"]["data"]["id"]
  end

  test "spray_wall_holds are lazy loaded and can be included" do
    assert_not serialize["data"]["relationships"]["spray_wall_holds"].key?("data")

    included = serialize(include: %i[spray_wall_holds])["included"]

    assert_equal @spray_wall.spray_wall_holds.map { |hold| hold.id.to_s }.sort, included.pluck("id").sort
  end

  test "attachments are empty by default" do
    assert_empty(serialize["data"]["attributes"]["attachments"])
  end

  test "picture attachment is included on demand" do
    @spray_wall.picture.attach(io: File.open(file_fixture("image.jpg")), filename: "image.jpg", content_type: "image/jpeg")

    attachments = serialize(params: { include_attachments: { SprayWall: %i[picture] } })["data"]["attributes"]["attachments"]

    assert attachments["picture"]["attached"]
  end

  test "picture attachment is not attached without picture" do
    attachments = serialize(params: { include_attachments: { SprayWall: %i[picture] } })["data"]["attributes"]["attachments"]

    assert_not attachments["picture"]["attached"]
  end
end
