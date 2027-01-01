# frozen_string_literal: true

require "test_helper"

class RockBarTest < ActiveSupport::TestCase
  setup do
    @rock_bar = rock_bars(:rock_bar_one)
  end

  test "rock bar is valid" do
    assert_predicate @rock_bar, :valid?
  end

  test "rock bar is invalid without polyline" do
    @rock_bar.polyline = nil

    assert_predicate @rock_bar, :invalid?
  end

  test "to_geo_json returns geojson format" do
    geo_json = @rock_bar.to_geo_json

    assert_equal "Feature", geo_json[:type]
    assert_equal "LineString", geo_json[:geometry][:type]
    assert_equal "RockBar", geo_json[:properties][:type]
    assert_equal @rock_bar.id, geo_json[:properties][:id]
    assert_equal @rock_bar.crag_id, geo_json[:properties][:crag_id]
    assert_nil geo_json[:properties][:sector_id]
    assert_nil geo_json[:properties][:icon]

    first_coord = @rock_bar.polyline.first

    assert_equal [ first_coord[1], first_coord[0] ], geo_json[:geometry][:coordinates].first
  end
end
