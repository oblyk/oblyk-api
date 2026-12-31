# frozen_string_literal: true

require "test_helper"

module CragWeather
  class RockClassTest < ActiveSupport::TestCase
    test "fast drying rocks" do
      %w[granite gneiss migmatite gabbro quartzite rhyolite andesite phonolite].each do |rock|
        assert_equal RockClass::FAST, RockClass.from_rocks([ rock ]), rock
      end
    end

    test "fast drying rocks that need a dryness check" do
      %w[sandstone slate schist basalt silex].each do |rock|
        assert_equal RockClass::FAST_RESERVED, RockClass.from_rocks([ rock ]), rock
      end
    end

    test "slow drying rocks" do
      %w[limestone conglomerate molasses serpentinite].each do |rock|
        assert_equal RockClass::SLOW, RockClass.from_rocks([ rock ]), rock
      end
    end

    test "every rock of Rock::LIST but resin is classified" do
      assert_equal Rock::LIST.sort - %w[resin], RockClass::BY_ROCK.keys.sort
    end

    test "the worst rock wins" do
      assert_equal RockClass::FAST_RESERVED, RockClass.from_rocks(%w[granite sandstone])
      assert_equal RockClass::SLOW, RockClass.from_rocks(%w[sandstone limestone granite])
      assert_equal RockClass::SLOW, RockClass.from_rocks(%w[limestone granite])
    end

    test "resin and unknown rocks are ignored" do
      assert_equal RockClass::FAST, RockClass.from_rocks(%w[resin granite])
      assert_equal RockClass::FAST, RockClass.from_rocks(%w[granite marble])
    end

    test "no known rock is slow, to stay cautious" do
      assert_equal RockClass::SLOW, RockClass.from_rocks(nil)
      assert_equal RockClass::SLOW, RockClass.from_rocks([])
      assert_equal RockClass::SLOW, RockClass.from_rocks(%w[resin])
      assert_equal RockClass::SLOW, RockClass.from_rocks(%w[marble])
    end

    test "recent rain weight by class" do
      assert_in_delta(-0.5, RockClass.recent_rain_per_mm(RockClass::FAST))
      assert_in_delta(-0.5, RockClass.recent_rain_per_mm(RockClass::FAST_RESERVED))
      assert_in_delta(-1.5, RockClass.recent_rain_per_mm(RockClass::SLOW))
    end
  end
end
