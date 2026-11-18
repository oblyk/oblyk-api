# frozen_string_literal: true

require "test_helper"

module CragWeather
  class OrientationTest < ActiveSupport::TestCase
    FakeRecord = Struct.new(:north, :north_east, :east, :south_east, :south, :south_west, :west, :north_west, keyword_init: true)

    test "from_record returns checked orientations in compass order" do
      record = FakeRecord.new(west: true, north: true, south: false)

      assert_equal %i[north west], Orientation.from_record(record)
    end

    test "from_record returns nothing when no face is checked" do
      assert_empty Orientation.from_record(FakeRecord.new)
    end

    test "wind facing the wall is exposed up to 60°" do
      assert_equal Orientation::EXPOSED, Orientation.wind_exposure(180.0, :south)
      assert_equal Orientation::EXPOSED, Orientation.wind_exposure(240.0, :south)
    end

    test "wind on the side of the wall is side up to 120°" do
      assert_equal Orientation::SIDE, Orientation.wind_exposure(241.0, :south)
      assert_equal Orientation::SIDE, Orientation.wind_exposure(90.0, :south)
    end

    test "wind from behind the wall is sheltered" do
      assert_equal Orientation::SHELTERED, Orientation.wind_exposure(0.0, :south)
      assert_equal Orientation::SHELTERED, Orientation.wind_exposure(59.0, :south)
    end

    test "wind exposure wraps around north" do
      assert_equal Orientation::EXPOSED, Orientation.wind_exposure(350.0, :north)
      assert_equal Orientation::EXPOSED, Orientation.wind_exposure(10.0, :north_west)
    end
  end
end
