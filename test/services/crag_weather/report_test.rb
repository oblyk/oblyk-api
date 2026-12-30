# frozen_string_literal: true

require "test_helper"

module CragWeather
  class ReportTest < ActiveSupport::TestCase
    NOW = Time.utc(2026, 6, 15, 10)

    test "scores every checked face and exposes the best one" do
      # 20°C: inside the north friction band [9, 22], outside the south one [3, 16]
      report = build([ slot(temperature: 20.0) ], orientations: %i[south north])

      assert_equal(%w[north south], report[:faces].pluck(:orientation))
      assert_in_delta 10.0, report[:faces][0][:score]
      assert_in_delta 8.5, report[:faces][1][:score]
      assert_equal "north", report[:best][:orientation]
      assert_in_delta 10.0, report[:best][:score]
      assert_equal "good", report[:best][:level]
      assert_equal({ date: "2026-06-16", start_hour: 14, end_hour: 15, sunrise: nil, sunset: nil }, report[:best][:next_good_window])
    end

    test "best face goes to the first face in compass order on a tie" do
      report = build([ slot ], orientations: %i[west east])

      assert_equal "east", report[:best][:orientation]
    end

    test "faces carry their good hours and mean score" do
      # north: 10 then 3.5 (0°C under its threshold), south: 8.5 twice
      report = build([ slot(temperature: 20.0), slot(hour: 15, temperature: 0.0) ], orientations: %i[south north])

      assert_equal([ 1, 2 ], report[:faces].pluck(:good_hours))
      assert_equal([ 6.75, 8.5 ], report[:faces].pluck(:mean_score))
      assert_equal 2, report[:best][:good_hours]
      assert_in_delta 8.5, report[:best][:mean_score]
    end

    test "the most good hours wins over the best score" do
      # north: 10 then 3.5 twice (1 good hour), south: 8.5 three times (3 good hours)
      slots = [ slot(temperature: 20.0), slot(hour: 15, temperature: 0.0), slot(hour: 16, temperature: 0.0) ]
      report = build(slots, orientations: %i[south north])

      assert_in_delta 10.0, report[:faces][0][:score]
      assert_equal "south", report[:best][:orientation]
      assert_equal 3, report[:best][:good_hours]
    end

    test "the best mean score breaks a tie on good hours" do
      # north: 10 then 2.5 (mean 6.25), south: 8.5 then 5.5 (mean 7): 1 good hour each
      report = build([ slot(temperature: 20.0), slot(hour: 15, temperature: -2.0) ], orientations: %i[south north])

      assert_equal([ 1, 1 ], report[:faces].pluck(:good_hours))
      assert_equal "south", report[:best][:orientation]
      assert_in_delta 7.0, report[:best][:mean_score]
    end

    test "ranking: good hours, then mean score, then score, then compass order" do
      face = { good_hours: 2, mean_score: 7.0, score: 9.0 }

      assert_ranks_above Report.ranking_key(face.merge(good_hours: 3, mean_score: 6.0, score: 6.0), 1), Report.ranking_key(face, 0)
      assert_ranks_above Report.ranking_key(face.merge(mean_score: 7.5, score: 8.0), 1), Report.ranking_key(face, 0)
      assert_ranks_above Report.ranking_key(face.merge(score: 9.5), 1), Report.ranking_key(face, 0)
      assert_ranks_above Report.ranking_key(face, 0), Report.ranking_key(face, 1)
    end

    test "a face without slot ranks after a scored one" do
      unscored = { good_hours: 0, mean_score: nil, score: nil }
      scored = { good_hours: 0, mean_score: 2.0, score: 3.0 }

      assert_ranks_above Report.ranking_key(scored, 1), Report.ranking_key(unscored, 0)
    end

    test "unknown orientations are ignored" do
      report = build([ slot ], orientations: %i[up south])

      assert_equal(%w[south], report[:faces].pluck(:orientation))
    end

    test "no checked face falls back to the unknown face summary" do
      report = build([ slot(recent_rain_6h: 2.0, wind_direction: 180.0, wind_speed: 20.0) ], orientations: [], rocks: %w[granite])

      assert_empty report[:faces]
      assert_nil report[:best][:orientation]
      assert_in_delta 5.5, report[:best][:score]
      assert_equal "ok", report[:best][:level]
    end

    test "the worst rock drives the score" do
      slots = [ slot(recent_rain_6h: 1.0, recent_rain_24h: 3.0) ]

      granite = build(slots, rocks: %w[granite])[:best][:score]
      sandstone = build(slots, rocks: %w[granite sandstone])[:best][:score]
      limestone = build(slots, rocks: %w[sandstone limestone])[:best][:score]

      assert_operator granite, :>, sandstone
      assert_operator sandstone, :>, limestone
    end

    test "rock class and dryness check are exposed" do
      assert_equal({ rock_class: "fast_reserved", check_dryness: true }, build([ slot ], rocks: %w[sandstone]).slice(:rock_class, :check_dryness))
      assert_equal({ rock_class: "fast", check_dryness: false }, build([ slot ], rocks: %w[granite]).slice(:rock_class, :check_dryness))
      assert_equal({ rock_class: "slow", check_dryness: false }, build([ slot ], rocks: nil).slice(:rock_class, :check_dryness))
    end

    test "rain and sun are passed through without being scored" do
      plain = build([ slot ])
      report = build([ slot ], rain: "exposed", sun: "shady")

      assert_equal "exposed", report[:rain]
      assert_equal "shady", report[:sun]
      assert_equal plain[:best], report[:best]
    end

    test "timezone and horizon are exposed" do
      report = build([ slot ])

      assert_equal "Europe/Paris", report[:timezone]
      assert_equal "CEST", report[:timezone_abbreviation]
      assert_equal 7200, report[:utc_offset_seconds]
      assert_equal 72, report[:horizon_hours]
    end

    test "scores are rounded to 2 decimals" do
      # 6 + 0.5 - 0.5 x (1/3 mm) x 1.0 (west face, wind from the east: sheltered)
      report = build([ slot(recent_rain_6h: 1.0 / 3, wind_direction: 90.0, wind_speed: 5.0) ], orientations: %i[west], rocks: %w[granite])

      assert_in_delta 6.33, report[:best][:score], 1e-12
      assert_in_delta 6.33, report[:faces][0][:score], 1e-12
      assert_in_delta 6.33, report[:best][:mean_score], 1e-12
    end

    test "the best face carries its hourly detail" do
      # 20°C: inside the north friction band [9, 22], outside the south one [3, 16]
      report = build([ slot(temperature: 20.0) ], orientations: %i[south north])
      day = report[:best][:days].sole

      assert_equal "2026-06-16", day[:date]
      assert_equal [ 14 ], day[:hours]
      assert_equal [ 10.0 ], day[:scores]
      assert_equal [ 20.0 ], day[:temperature]
      assert_not report[:faces].any? { |face| face.key?(:days) }
    end

    test "the unknown face fallback carries its hourly detail" do
      report = build([ slot ], orientations: [])

      assert_equal [ 14 ], report[:best][:days].sole[:hours]
    end

    test "no scorable slot gives null scores and levels, the first face stays the best" do
      report = build([ slot(complete: false) ], orientations: %i[west east])

      assert_equal "east", report[:best][:orientation]
      assert_nil report[:best][:score]
      assert_nil report[:best][:level]
      assert_nil report[:best][:mean_score]
      assert_equal 0, report[:best][:good_hours]
      assert_empty report[:best][:days]
      assert(report[:faces].all? { |face| face[:score].nil? && face[:level].nil? && face[:mean_score].nil? })
    end

    private

    def assert_ranks_above(key, other)
      assert_equal 1, key <=> other, "expected #{key} to rank above #{other}"
    end

    def build(slots, orientations: %i[south], rocks: %w[limestone], rain: nil, sun: nil)
      forecast = Forecast.new(slots: slots, timezone: "Europe/Paris", timezone_abbreviation: "CEST", utc_offset_seconds: 7200, elevation: nil)
      Report.build(forecast, orientations: orientations, rocks: rocks, now: NOW, rain: rain, sun: sun)
    end

    # Neutral slot on 16/06 at 14h (Paris): fine weather, 15°C, no rain.
    def slot(**attributes)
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
      Slot.new(**defaults.merge(attributes))
    end
  end
end
