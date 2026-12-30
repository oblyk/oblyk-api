# frozen_string_literal: true

require "test_helper"

module CragWeather
  # Daylight slots bounded by sunrise and sunset (Open-Meteo daily block).
  #
  # Winter fixture in Paris time (CET, UTC+1), fine weather all day: every
  # daylight slot is good, so the good window spans the daylight slots.
  class DaylightTest < ActiveSupport::TestCase
    test "winter: sunrise 8h06 and sunset 17h03 give the 8h to 17h slots" do
      # 8h slot: 54 min of daylight, kept; 17h slot: 3 min, left out
      window = good_window("2026-12-30", "08:06", "17:03")

      assert_equal 8, window[:start_hour]
      assert_equal 17, window[:end_hour]
    end

    test "winter in Brittany: sunrise at 9h05 keeps the 9h slot" do
      window = good_window("2026-12-30", "09:05", "17:15")

      assert_equal 9, window[:start_hour]
      assert_equal 17, window[:end_hour]
    end

    test "summer: daylight wider than the fallback hours" do
      window = good_window("2026-06-21", "05:55", "21:15", utc_offset_seconds: 7200, abbreviation: "CEST")

      assert_equal 6, window[:start_hour]
      assert_equal 21, window[:end_hour]
    end

    test "fallback: without sunrise and sunset, slots from 7h to 20h included" do
      window = good_window("2026-12-30", nil, nil)

      assert_equal 7, window[:start_hour]
      assert_equal 21, window[:end_hour]
      assert_nil window[:sunrise]
      assert_nil window[:sunset]
    end

    test "fallback is per date: a day with an unreadable sunset uses 7h to 20h" do
      json = winter_json("2026-12-30", "08:06", "17:03")
      json["daily"]["sunset"][1] = nil
      forecast = Forecast.from_open_meteo(json)

      assert_equal %w[2026-12-30], forecast.daylight.keys
      assert_equal (7..20).to_a, hours_on(forecast, "2026-12-31")
    end

    test "slot across sunset: 29 minutes of daylight left out, 30 kept" do
      assert_equal 17, good_window("2026-12-30", "08:06", "17:29")[:end_hour]
      assert_equal 18, good_window("2026-12-30", "08:06", "17:30")[:end_hour]
    end

    test "window exposes sunrise and sunset in the forecast timezone" do
      window = good_window("2026-12-30", "08:06", "17:32")

      assert_equal 18, window[:end_hour]
      assert_equal "2026-12-30T08:06:00+01:00", window[:sunrise]
      assert_equal "2026-12-30T17:32:00+01:00", window[:sunset]
    end

    test "sunrise and sunset labels carry the response offset, like the hourly ones" do
      forecast = Forecast.from_open_meteo(winter_json("2026-12-30", "08:06", "17:03"))

      assert_equal Time.utc(2026, 12, 30, 7, 6), forecast.daylight["2026-12-30"][:sunrise]
      assert_equal Time.utc(2026, 12, 30, 16, 3), forecast.daylight["2026-12-30"][:sunset]
    end

    test "sunset before sunrise is ignored" do
      forecast = Forecast.from_open_meteo(winter_json("2026-12-30", "17:03", "08:06"))

      assert_empty forecast.daylight
    end

    private

    # One day plus the next, fine weather, sunrise and sunset on every day
    # (nil leaves the daily block out).
    def winter_json(date, sunrise, sunset, utc_offset_seconds: 3600, abbreviation: "CET")
      days = [ Date.parse(date), Date.parse(date) + 1 ].map(&:iso8601)
      labels = days.flat_map { |day| (0..23).map { |hour| format("%<day>sT%<hour>02d:00", day: day, hour: hour) } }
      json = {
        "timezone" => "Europe/Paris",
        "timezone_abbreviation" => abbreviation,
        "utc_offset_seconds" => utc_offset_seconds,
        "hourly" => {
          "time" => labels,
          "temperature_2m" => [ 10.0 ] * labels.size,
          "wind_speed_10m" => [ 0.0 ] * labels.size,
          "precipitation" => [ 0.0 ] * labels.size,
          "weather_code" => [ 0 ] * labels.size
        }
      }
      return json if sunrise.nil?

      json.merge("daily" => { "time" => days, "sunrise" => days.map { |day| "#{day}T#{sunrise}" }, "sunset" => days.map { |day| "#{day}T#{sunset}" } })
    end

    def good_window(date, sunrise, sunset, **options)
      forecast = Forecast.from_open_meteo(winter_json(date, sunrise, sunset, **options))
      Summary.for_face(forecast, rock_class: RockClass::FAST, orientation: nil, now: midnight(forecast, date))[:next_good_window]
    end

    def hours_on(forecast, date)
      scored = Summary.score_slots(forecast, rock_class: RockClass::FAST, orientation: nil, now: midnight(forecast, date))
      scored.filter_map { |_slot, _score, local| local.hour if local.to_date.iso8601 == date }
    end

    # Just before local midnight of date, so the whole day is upcoming.
    def midnight(forecast, date)
      year, month, day = date.split("-").map(&:to_i)
      Time.utc(year, month, day) - forecast.utc_offset_seconds - 1
    end
  end
end
