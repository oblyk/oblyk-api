# frozen_string_literal: true

require "test_helper"

class CragRouteSerializerTest < ActiveSupport::TestCase
  setup do
    @user = users(:normal_user)
    @crag_route = crag_routes(:route_one)
    @serializer = CragRouteSerializer.new(@crag_route, params: { current_user: @user })
    @serialization = JSON.parse(@serializer.serializable_hash.to_json)
  end

  test "It contains the basic attributes" do
    attributes = @serialization["data"]["attributes"]

    assert_equal @crag_route.id, attributes["id"]
    assert_equal @crag_route.name, attributes["name"]
    if @crag_route.slug_name
      assert_equal @crag_route.slug_name, attributes["slug_name"]
    else
      assert_nil attributes["slug_name"]
    end

    assert_equal @crag_route.height, attributes["height"]
    assert_equal @crag_route.climbing_type, attributes["climbing_type"]
    assert_equal @crag_route.sections_count, attributes["sections_count"]
    assert_equal @crag_route.crag_id, attributes["crag_id"]
    assert_equal @crag_route.grade_to_s, attributes["grade_to_s"]
    assert_equal @crag_route.app_path, attributes["app_path"]
  end

  test "It contains the grade_gap attribute" do
    attributes = @serialization["data"]["attributes"]

    assert_equal @crag_route.max_grade_value, attributes["grade_gap"]["max_grade_value"]
    assert_equal @crag_route.min_grade_value, attributes["grade_gap"]["min_grade_value"]
    assert_equal @crag_route.max_grade_text, attributes["grade_gap"]["max_grade_text"]
    assert_equal @crag_route.min_grade_text, attributes["grade_gap"]["min_grade_text"]
  end

  test "It contains the photo attribute" do
    attributes = @serialization["data"]["attributes"]

    assert attributes.key?("photo")
    assert attributes["photo"].key?("id")
    assert attributes["photo"].key?("attachments")
  end

  test "It contains the relationships" do
    relationships = @serialization["data"]["relationships"]

    assert_not_nil relationships["crag"]
    assert_equal @crag_route.crag_id, relationships["crag"]["data"]["id"].to_i
  end

  test "It contains the difficulty_appreciation_status attribute" do
    @crag_route.difficulty_appreciation = -0.4
    attributes = JSON.parse(CragRouteSerializer.new(@crag_route, params: { current_user: @user }).serializable_hash.to_json)["data"]["attributes"]

    assert_equal "pretty_soft", attributes["difficulty_appreciation_status"]
  end

  test "It contains the crag_app_path attribute" do
    assert_equal @crag_route.crag_app_path, @serialization["data"]["attributes"]["crag_app_path"]
  end

  test "It contains the details only if specified" do
    assert_not @serialization["data"]["attributes"].key?("sections")

    json = CragRouteSerializer.new(@crag_route, params: { current_user: @user, with_details: [ :CragRoute ] }).flat_hash

    assert_empty %i[sections ascent_comments versions_count link_count alert_count history] - json.keys
  end

  test "It hides the grades of the sections when they are protected" do
    @crag_route.crag.grade_protection_level = 1
    json = CragRouteSerializer.new(@crag_route, params: { with_details: [ :CragRoute ] }).flat_hash

    assert json[:masked]
    assert_equal([ nil ], json[:sections].pluck(:grade))
    assert_equal "6a", @crag_route.sections.first["grade"], "the record must not be changed"
  end
end
