# frozen_string_literal: true

require "test_helper"

module CragWeather
  class ScoringTest < ActiveSupport::TestCase
    test "level thresholds" do
      assert_equal Scoring::GOOD, Scoring.level(7.0)
      assert_equal Scoring::OK, Scoring.level(6.99)
      assert_equal Scoring::OK, Scoring.level(4.0)
      assert_equal Scoring::BAD, Scoring.level(3.99)
    end

    test "WMO categories without active precipitation" do
      # 15°C, dry, no wind: clean slots get +2.0 (dry) +1.5 (ideal temperature)
      assert_in_delta 10.0, score(weather_code: 1)  # clear: 6 + 0.5 + 3.5, clamped
      assert_in_delta 9.5, score(weather_code: 3)   # overcast: no adjustment, 6 + 3.5
      assert_in_delta 3.0, score(weather_code: 63)  # heavy rain: 6 - 3, no bonus
      assert_in_delta 2.0, score(weather_code: 86)  # snow: 6 - 4, no bonus
      assert_in_delta 0.0, score(weather_code: 99)  # storm: 6 - 6, no bonus
    end

    test "active precipitation replaces the WMO adjustment" do
      # 6 - 2.5 x 2 mm, the storm penalty is not added on top
      assert_in_delta 1.0, score(precipitation: 2.0, weather_code: 95)
    end

    test "drizzle under the active threshold cancels the drying wind and excellence bonuses" do
      # 6 + 0.5 (clear, 0.3 mm is not active rain) and nothing else
      assert_in_delta 6.5, score(precipitation: 0.3, wind_direction: 180.0, wind_speed: 20.0, orientation: :south, rock_class: RockClass::FAST)
    end

    private

    def score(orientation: nil, rock_class: RockClass::SLOW, **attributes)
      defaults = {
        date: "2026-06-16",
        hour: 14,
        temperature: 15.0,
        wind_speed: 0.0,
        wind_direction: 0.0,
        precipitation: 0.0,
        precipitation_probability: 0.0,
        weather_code: 0,
        recent_rain_6h: 0.0,
        recent_rain_24h: 0.0,
        complete: true
      }
      Scoring.score_slot(Slot.new(**defaults.merge(attributes)), rock_class: rock_class, orientation: orientation)
    end
  end
end
