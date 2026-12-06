# frozen_string_literal: true

require "test_helper"

class CragRouteTest < ActiveSupport::TestCase
  setup do
    @route_one = crag_routes(:route_one)
    @route_two = crag_routes(:route_two)
    @multi_pitch = crag_routes(:multi_pitch_route)
  end

  test "crag_route is valid" do
    assert_predicate @route_one, :valid?
  end

  test "crag_route is invalid without name" do
    @route_one.name = nil

    assert_predicate @route_one, :invalid?
  end

  test "crag_route is invalid without climbing_type" do
    @route_one.climbing_type = nil

    assert_predicate @route_one, :invalid?
  end

  test "crag_route is invalid with wrong climbing_type" do
    @route_one.climbing_type = "invalid_type"

    assert_predicate @route_one, :invalid?
  end

  test "crag_route is invalid with negative height" do
    @route_one.height = -1

    assert_predicate @route_one, :invalid?
  end

  test "rich_name returns grade and name" do
    assert_equal "6a - Route One", @route_one.rich_name
  end

  test "grade_to_s returns pitch count for multi_pitch" do
    assert_equal "2L.", @multi_pitch.grade_to_s
  end

  test "grade_to_s returns grade text for single pitch" do
    assert_equal "6a", @route_one.grade_to_s
  end

  test "app_path returns correct path" do
    assert_equal "/crag-routes/#{@route_one.id}/#{@route_one.slug_name}", @route_one.app_path
  end

  test "latitude and longitude returns crag coordinates if no sector" do
    assert_equal @route_one.crag.latitude, @route_one.latitude
    assert_equal @route_one.crag.longitude, @route_one.longitude
  end

  test "latitude and longitude returns sector coordinates if sector present" do
    assert_equal @route_two.crag_sector.latitude, @route_two.latitude
    assert_equal @route_two.crag_sector.longitude, @route_two.longitude
  end

  test "historize_location sets location before validation" do
    route = CragRoute.new(
      name: "New Route",
      crag: crags(:rocher_des_aures),
      climbing_type: "sport_climbing",
      sections: [ { grade: "6a", climbing_type: "sport_climbing" } ]
    )
    route.valid?

    assert_equal [ route.crag.latitude.to_s, route.crag.longitude.to_s ], route.location
  end

  test "historize_grade_gap sets grade values and texts" do
    route = CragRoute.new(
      name: "Gap Route",
      crag: crags(:rocher_des_aures),
      climbing_type: "multi_pitch",
      sections: [
        { grade: "5c", climbing_type: "sport_climbing" },
        { grade: "6a", climbing_type: "sport_climbing" }
      ]
    )
    route.save

    assert_equal "5c", route.min_grade_text
    assert_equal "6a", route.max_grade_text
    assert_equal Grade.to_value("5c"), route.min_grade_value
    assert_equal Grade.to_value("6a"), route.max_grade_value
  end

  test "validate_sections ensures grade is present" do
    @route_one.sections = [ { climbing_type: "sport_climbing" } ]

    assert_predicate @route_one, :invalid?
  end

  test "validate_sections ensures grade is valid if present" do
    @route_one.sections = [ { grade: "12z", climbing_type: "sport_climbing" } ]

    assert_predicate @route_one, :invalid?
    assert_includes @route_one.errors[:grade], I18n.t("activerecord.errors.messages.inclusion")
  end

  test "difficulty_appreciation_status follows front thresholds" do
    route = CragRoute.new
    {
      1.0 => "hard",
      0.6 => "hard",
      0.59 => "pretty_hard",
      0.2 => "pretty_hard",
      0.19 => "just",
      0.0 => "just",
      -0.2 => "just",
      -0.21 => "pretty_soft",
      -0.6 => "pretty_soft",
      -0.61 => "soft",
      -1.0 => "soft"
    }.each do |value, status|
      route.difficulty_appreciation = value

      assert_equal status, route.difficulty_appreciation_status, "difficulty_appreciation = #{value}"
    end
  end

  test "difficulty_appreciation_status is nil without votes" do
    assert_nil CragRoute.new(difficulty_appreciation: nil).difficulty_appreciation_status
  end

  test "summary_to_json exposes difficulty_appreciation_status" do
    @route_one.difficulty_appreciation = 0.7

    assert_equal "hard", @route_one.summary_to_json[:difficulty_appreciation_status]
    assert_in_delta 0.7, @route_one.summary_to_json[:difficulty_appreciation]
    assert_equal "hard", @route_one.detail_to_json[:difficulty_appreciation_status]
  end

  test "crag_app_path points to the route inside its crag page" do
    @route_one.slug_name = "ma-voie"
    @route_one.crag.slug_name = "ma-falaise"

    assert_equal "/crags/#{@route_one.crag_id}/ma-falaise/routes/#{@route_one.id}/ma-voie", @route_one.crag_app_path
    assert_equal "/crag-routes/#{@route_one.id}/ma-voie", @route_one.app_path
  end

  test "summary_to_json exposes crag_app_path" do
    assert_equal @route_one.crag_app_path, @route_one.summary_to_json[:crag_app_path]
    assert_equal @route_one.crag_app_path, @route_one.summary_to_json(with_crag_in_sector: false)[:crag_app_path]
  end
end
