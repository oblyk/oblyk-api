# frozen_string_literal: true

require "test_helper"

module CragWeather
  class ForecastTest < ActiveSupport::TestCase
    test "neutral slot (15°C, no rain, code 0) is good" do
      forecast = Forecast.from_open_meteo(open_meteo_json)

      assert_equal Scoring::GOOD, Scoring.level(neutral_score(forecast.slots[0]))
    end

    test "neutral slot scores at least 6" do
      forecast = Forecast.from_open_meteo(open_meteo_json)

      assert_operator neutral_score(forecast.slots[0]), :>=, 6.0
    end

    test "active precipitation (1 mm/h) is bad" do
      forecast = Forecast.from_open_meteo(open_meteo_json(precipitation: series(0.0, 0 => 1.0)))

      assert_equal Scoring::BAD, Scoring.level(neutral_score(forecast.slots[0]))
    end

    test "WMO storm code (95) is bad, close to 0" do
      forecast = Forecast.from_open_meteo(open_meteo_json(weather_code: series(0, 0 => 95)))
      score = neutral_score(forecast.slots[0])

      assert_equal Scoring::BAD, Scoring.level(score)
      assert_operator score, :<, 2.0
    end

    test "WMO heavy snow code (75) is bad" do
      forecast = Forecast.from_open_meteo(open_meteo_json(weather_code: series(0, 0 => 75)))

      assert_equal Scoring::BAD, Scoring.level(neutral_score(forecast.slots[0]))
    end

    test "precipitation probability of 70 % or more is bad" do
      forecast = Forecast.from_open_meteo(open_meteo_json(precipitation_probability: series(0.0, 0 => 75.0)))

      assert_equal Scoring::BAD, Scoring.level(neutral_score(forecast.slots[0]))
    end

    test "precipitation probability between 40 and 69 % is ok" do
      forecast = Forecast.from_open_meteo(open_meteo_json(precipitation_probability: series(0.0, 0 => 45.0)))

      assert_equal Scoring::OK, Scoring.level(neutral_score(forecast.slots[0]))
    end

    test "precipitation probability under 40 % is good" do
      forecast = Forecast.from_open_meteo(open_meteo_json(precipitation_probability: series(0.0, 0 => 35.0)))

      assert_equal Scoring::GOOD, Scoring.level(neutral_score(forecast.slots[0]))
    end

    test "moderate dry cold (3°C) is still good" do
      forecast = Forecast.from_open_meteo(open_meteo_json(temperature_2m: series(3.0)))

      assert_equal Scoring::GOOD, Scoring.level(neutral_score(forecast.slots[0]))
    end

    test "temperature close to 0°C is ok (residual cold penalty)" do
      forecast = Forecast.from_open_meteo(open_meteo_json(temperature_2m: series(0.0)))

      assert_equal Scoring::OK, Scoring.level(neutral_score(forecast.slots[0]))
    end

    test "rain within the previous 6 hours is accumulated and lowers the score to ok" do
      forecast = Forecast.from_open_meteo(open_meteo_json(precipitation: series(0.0, 5 => 1.0)))

      assert_equal Scoring::BAD, Scoring.level(neutral_score(forecast.slots[5]))
      assert_operator forecast.slots[6].recent_rain_6h, :>, 0.0
      assert_equal Scoring::OK, Scoring.level(neutral_score(forecast.slots[6]))
    end

    test "rain older than 6 hours only counts for slow drying rock" do
      forecast = Forecast.from_open_meteo(open_meteo_json(precipitation: series(0.0, 0 => 1.0)))
      slot = forecast.slots[13]

      assert_in_delta 0.0, slot.recent_rain_6h
      assert_in_delta 1.0, slot.recent_rain_24h
      assert_equal Scoring::GOOD, Scoring.level(Scoring.score_slot(slot, rock_class: RockClass::FAST))
      assert_equal Scoring::OK, Scoring.level(Scoring.score_slot(slot, rock_class: RockClass::SLOW))
    end

    test "rain older than 24 hours is forgotten" do
      forecast = Forecast.from_open_meteo(open_meteo_json(precipitation: series(0.0, 0 => 1.0)))

      assert_in_delta 1.0, forecast.slots[24].recent_rain_24h
      assert_in_delta 0.0, forecast.slots[25].recent_rain_24h
    end

    test "date and hour are read from the time string" do
      forecast = Forecast.from_open_meteo(open_meteo_json)

      assert_equal "2026-06-15", forecast.slots[14].date
      assert_equal 14, forecast.slots[14].hour
      assert_equal "2026-06-16", forecast.slots[38].date
      assert_equal 14, forecast.slots[38].hour
    end

    test "missing optional series default to 0" do
      forecast = Forecast.from_open_meteo(open_meteo_json(wind_direction_10m: nil, precipitation_probability: nil))

      assert_in_delta 0.0, forecast.slots[0].wind_direction
      assert_in_delta 0.0, forecast.slots[0].precipitation_probability
      assert forecast.slots[0].complete
    end

    test "null values inside optional series default to 0" do
      forecast = Forecast.from_open_meteo(
        open_meteo_json(wind_direction_10m: series(180.0, 3 => nil), precipitation_probability: series(10.0, 3 => nil))
      )

      assert_in_delta 0.0, forecast.slots[3].wind_direction
      assert_in_delta 0.0, forecast.slots[3].precipitation_probability
      assert forecast.slots[3].complete
      assert_in_delta 180.0, forecast.slots[4].wind_direction
    end

    test "a null value inside a required series makes only its slot incomplete" do
      %w[temperature_2m precipitation wind_speed_10m weather_code].each do |name|
        json = open_meteo_json
        json["hourly"][name][3] = nil
        forecast = Forecast.from_open_meteo(json)

        assert_not forecast.slots[3].complete, "#{name} null should make the slot incomplete"
        assert forecast.slots[2].complete
        assert forecast.slots[4].complete
      end
    end

    test "a missing required series makes every slot incomplete" do
      forecast = Forecast.from_open_meteo(open_meteo_json(temperature_2m: nil))

      assert_equal 72, forecast.slots.size
      assert(forecast.slots.none?(&:complete))
    end

    test "a series shorter than time makes the trailing slots incomplete" do
      forecast = Forecast.from_open_meteo(open_meteo_json(weather_code: Array.new(70, 0)))

      assert forecast.slots[69].complete
      assert_not forecast.slots[70].complete
    end

    test "null precipitation counts as dry in the recent rain sums" do
      forecast = Forecast.from_open_meteo(open_meteo_json(precipitation: series(1.0, 5 => nil)))

      assert_in_delta 5.0, forecast.slots[6].recent_rain_6h
    end

    test "null times are skipped" do
      json = open_meteo_json
      json["hourly"]["time"][0] = nil
      forecast = Forecast.from_open_meteo(json)

      assert_equal 71, forecast.slots.size
      assert_equal 1, forecast.slots[0].hour
    end

    test "missing hourly block gives an empty forecast" do
      forecast = Forecast.from_open_meteo({})

      assert_empty forecast.slots
      assert_equal 0, forecast.utc_offset_seconds
    end

    test "timezone, offset and elevation are read from the response" do
      forecast = Forecast.from_open_meteo(open_meteo_json)

      assert_equal "Europe/Paris", forecast.timezone
      assert_equal "CEST", forecast.timezone_abbreviation
      assert_equal 7200, forecast.utc_offset_seconds
      assert_in_delta 540.0, forecast.elevation
    end

    test "starts_at converts local slot time to UTC with the response offset" do
      forecast = Forecast.from_open_meteo(open_meteo_json)

      assert_equal Time.utc(2026, 6, 15, 12), forecast.starts_at(forecast.slots[14])
    end

    test "local_time is the wall-clock time in the forecast timezone, DST included" do
      # Labels at the fixed CEST offset, the 26/10 is already in CET
      forecast = Forecast.new(slots: [], timezone: "Europe/Paris", timezone_abbreviation: "CEST", utc_offset_seconds: 7200, elevation: nil)
      local = forecast.local_time(Slot.new(**forecast_slot_attributes("2026-10-26", 8)))

      assert_equal [ Date.new(2026, 10, 26), 7, 3600 ], [ local.to_date, local.hour, local.utc_offset ]
    end

    test "local_time falls back on the response offset when the timezone is unknown" do
      [ nil, "Mars/Olympus" ].each do |timezone|
        forecast = Forecast.new(slots: [], timezone: timezone, timezone_abbreviation: nil, utc_offset_seconds: 7200, elevation: nil)
        local = forecast.local_time(Slot.new(**forecast_slot_attributes("2026-10-26", 8)))

        assert_equal [ 8, 7200 ], [ local.hour, local.utc_offset ], timezone.inspect
      end
    end

    test "score always stays within 0 and 10" do
      forecast = Forecast.from_open_meteo(open_meteo_json(weather_code: series(95)))

      forecast.slots.each do |slot|
        score = neutral_score(slot)

        assert_operator score, :>=, 0.0
        assert_operator score, :<=, 10.0
      end
    end

    private

    def forecast_slot_attributes(date, hour)
      {
        date: date, hour: hour, temperature: 15.0, wind_speed: 0.0, wind_direction: 0.0, precipitation: 0.0,
        precipitation_probability: 0.0, weather_code: 0, recent_rain_6h: 0.0, recent_rain_24h: 0.0, complete: true
      }
    end

    # Score of a slot with an unknown face on limestone (the neutral reference).
    def neutral_score(slot)
      Scoring.score_slot(slot, rock_class: RockClass::SLOW)
    end

    # 72 values, all `default` except the given index => value overrides.
    def series(default, overrides = {})
      values = Array.new(72, default)
      overrides.each { |index, value| values[index] = value }
      values
    end

    # Neutral Open-Meteo response over 3 days (15/06 to 17/06, Paris local time).
    # Useful indexes: [0] = 15/06 00h, [14] = 15/06 14h, [38] = 16/06 14h, [62] = 17/06 14h
    def open_meteo_json(**overrides)
      hourly = {
        "time" => (15..17).flat_map { |day| (0..23).map { |hour| format("2026-06-%<day>02dT%<hour>02d:00", day: day, hour: hour) } },
        "temperature_2m" => series(15.0),
        "wind_speed_10m" => series(0.0),
        "wind_direction_10m" => series(0.0),
        "precipitation" => series(0.0),
        "precipitation_probability" => series(0.0),
        "weather_code" => series(0)
      }
      overrides.each do |name, values|
        if values.nil?
          hourly.delete(name.to_s)
        else
          hourly[name.to_s] = values
        end
      end

      {
        "timezone" => "Europe/Paris",
        "timezone_abbreviation" => "CEST",
        "utc_offset_seconds" => 7200,
        "elevation" => 540.0,
        "hourly" => hourly
      }
    end
  end
end
