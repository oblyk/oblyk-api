# frozen_string_literal: true

require "test_helper"

module CragWeather
  # Frozen clock:
  #   now    = 2026-06-15T10:00:00Z (Paris 12h, summer UTC+2)
  #   cutoff = 2026-06-18T10:00:00Z (72 h after now)
  # Slots are in Paris local time (offset 7200) unless stated otherwise:
  #   Paris 11h on 15/06 = 9h UTC  -> past, excluded
  #   Paris 14h on 15/06 = 12h UTC -> future, included
  #   Paris 14h on 17/06 = 12h UTC -> future and before cutoff, included
  #   Paris 14h on 18/06 = 12h UTC -> after cutoff, excluded
  class SummaryTest < ActiveSupport::TestCase
    NOW = Time.utc(2026, 6, 15, 10)

    # Edge cases

    test "empty forecast has no score, no level and no good window" do
      summary = summarize(forecast([]), :south)

      assert_nil summary[:level]
      assert_nil summary[:score]
      assert_nil summary[:mean_score]
      assert_equal 0, summary[:good_hours]
      assert_nil summary[:next_good_window]
    end

    test "slots all in the past leave the summary unscored" do
      assert_unscored summarize(forecast([ slot("2026-06-15", 11) ]), :south)
    end

    test "night slots (6h, 21h) are filtered out" do
      slots = [ slot("2026-06-16", 6), slot("2026-06-16", 21) ]

      assert_unscored summarize(forecast(slots), :south)
    end

    test "slots after the 72 h cutoff leave the summary unscored" do
      assert_unscored summarize(forecast([ slot("2026-06-18", 14) ]), :south)
    end

    test "slot on the last day before cutoff is included" do
      assert_equal Scoring::GOOD, summarize(forecast([ slot("2026-06-17", 14) ]), :south)[:level]
    end

    # Overall score

    test "one good slot in the window makes the summary good" do
      assert_equal Scoring::GOOD, summarize(forecast([ slot("2026-06-16", 14) ]), :south)[:level]
    end

    test "score is the best slot of the window" do
      slots = [ slot("2026-06-16", 14), slot("2026-06-16", 15, precipitation: 1.0) ]

      assert_operator summarize(forecast(slots), :south)[:score], :>=, 6.0
    end

    test "good hours count the good slots and mean score averages every slot" do
      # south face: 8.5 at 20°C, 10 at 4°C, 5.5 at -2°C (ok)
      slots = [ slot("2026-06-16", 14, temperature: 20.0), slot("2026-06-16", 15, temperature: 4.0), slot("2026-06-16", 16, temperature: -2.0) ]
      summary = summarize(forecast(slots), :south)

      assert_equal 2, summary[:good_hours]
      assert_in_delta 8.0, summary[:mean_score]
      assert_in_delta 10.0, summary[:score]
    end

    test "night and past slots are left out of good hours and mean score" do
      slots = [ slot("2026-06-15", 11), slot("2026-06-16", 6, temperature: -2.0), slot("2026-06-16", 14) ]
      summary = summarize(forecast(slots), :south)

      assert_equal 1, summary[:good_hours]
      assert_in_delta summary[:score], summary[:mean_score]
    end

    test "only bad slots make the summary bad" do
      slots = [ slot("2026-06-16", 14, precipitation: 1.0), slot("2026-06-16", 15, precipitation: 1.0) ]

      assert_equal Scoring::BAD, summarize(forecast(slots), :south)[:level]
    end

    test "ok and bad slots without good make the summary ok" do
      slots = [ slot("2026-06-16", 14, precipitation_probability: 65.0), slot("2026-06-16", 15, precipitation: 1.0) ]

      assert_equal Scoring::OK, summarize(forecast(slots), :south)[:level]
    end

    # Numeric score

    test "storm scores under 2" do
      assert_operator summarize(forecast([ slot("2026-06-16", 14, weather_code: 95) ]), :south)[:score], :<, 2.0
    end

    test "clear sky with a facing drying wind scores above 7" do
      slots = [ slot("2026-06-16", 14, weather_code: 0, wind_direction: 180.0, wind_speed: 20.0) ]

      assert_operator summarize(forecast(slots), :south, RockClass::FAST)[:score], :>, 7.0
    end

    test "score always stays within 0 and 10" do
      slots = [ slot("2026-06-16", 14, weather_code: 95, precipitation: 5.0) ]
      score = summarize(forecast(slots), :north)[:score]

      assert_operator score, :>=, 0.0
      assert_operator score, :<=, 10.0
    end

    # Good window

    test "no good slot gives no good window" do
      slots = [ slot("2026-06-16", 14, precipitation_probability: 65.0) ]

      assert_nil summarize(forecast(slots), :south)[:next_good_window]
    end

    test "good window has the right date and start hour" do
      slots = [ slot("2026-06-16", 14), slot("2026-06-16", 15), slot("2026-06-16", 16) ]
      window = summarize(forecast(slots), :south)[:next_good_window]

      assert_equal "2026-06-16", window[:date]
      assert_equal 14, window[:start_hour]
    end

    test "good window end hour is the last slot hour plus one" do
      slots = [ slot("2026-06-16", 14), slot("2026-06-16", 15), slot("2026-06-16", 16) ]

      assert_equal 17, summarize(forecast(slots), :south)[:next_good_window][:end_hour]
    end

    test "good window followed by a bad slot keeps only the first window" do
      slots = [
        slot("2026-06-16", 14),
        slot("2026-06-16", 15),
        slot("2026-06-16", 16, precipitation: 1.0),
        slot("2026-06-16", 17)
      ]
      window = summarize(forecast(slots), :south)[:next_good_window]

      assert_equal 14, window[:start_hour]
      assert_equal 16, window[:end_hour]
    end

    test "good window never spans the night" do
      slots = [
        slot("2026-06-16", 19),
        slot("2026-06-16", 20),
        slot("2026-06-17", 7),
        slot("2026-06-17", 8),
        slot("2026-06-17", 9, precipitation: 1.0)
      ]
      window = summarize(forecast(slots), :south)[:next_good_window]

      assert_equal "2026-06-16", window[:date]
      assert_equal 19, window[:start_hour]
      assert_equal 21, window[:end_hour]
    end

    test "an hourly gap within the day closes the good window" do
      slots = [ slot("2026-06-16", 14), slot("2026-06-16", 15), slot("2026-06-16", 18) ]
      window = summarize(forecast(slots), :south)[:next_good_window]

      assert_equal 14, window[:start_hour]
      assert_equal 16, window[:end_hour]
    end

    test "an incomplete slot is not scored and closes the good window" do
      slots = [ slot("2026-06-16", 14), slot("2026-06-16", 15, complete: false), slot("2026-06-16", 16) ]
      window = summarize(forecast(slots), :south)[:next_good_window]

      assert_equal 14, window[:start_hour]
      assert_equal 15, window[:end_hour]
    end

    test "only incomplete slots leave the summary unscored" do
      assert_unscored summarize(forecast([ slot("2026-06-16", 14, complete: false) ]), :south)
    end

    # Orientation adjustments (temperature)

    test "north face (+4°C): 4°C is under the 6°C threshold, ok" do
      assert_equal Scoring::OK, summarize(forecast([ slot("2026-06-16", 14, temperature: 4.0) ]), :north)[:level]
    end

    test "north face (+4°C): 7°C is above the 6°C threshold, good" do
      assert_equal Scoring::GOOD, summarize(forecast([ slot("2026-06-16", 14, temperature: 7.0) ]), :north)[:level]
    end

    test "south face (-2°C): 7°C is above the 0°C threshold, good" do
      assert_equal Scoring::GOOD, summarize(forecast([ slot("2026-06-16", 14, temperature: 7.0) ]), :south)[:level]
    end

    test "north east face (+3°C): 3°C is under the 5°C threshold, ok" do
      assert_equal Scoring::OK, summarize(forecast([ slot("2026-06-16", 14, temperature: 3.0) ]), :north_east)[:level]
    end

    test "east face (0°C): 6°C is above the 2°C threshold, good" do
      assert_equal Scoring::GOOD, summarize(forecast([ slot("2026-06-16", 14, temperature: 6.0) ]), :east)[:level]
    end

    test "east face: 0°C is under the 2°C threshold, ok" do
      assert_equal Scoring::OK, summarize(forecast([ slot("2026-06-16", 14, temperature: 0.0) ]), :east)[:level]
    end

    # Recent rain x wind exposure

    test "recent rain with a strong facing wind cancels the penalty, but wet rock stays ok" do
      slots = [ slot("2026-06-16", 14, recent_rain_6h: 2.0, wind_direction: 180.0, wind_speed: 20.0) ]

      assert_equal Scoring::OK, summarize(forecast(slots), :south, RockClass::FAST)[:level]
    end

    test "light recent rain on fast drying rock: soft penalty, ok but not good" do
      slots = [ slot("2026-06-16", 14, recent_rain_6h: 2.0, wind_direction: 180.0, wind_speed: 10.0) ]

      assert_equal Scoring::OK, summarize(forecast(slots), :south, RockClass::FAST)[:level]
    end

    test "recent rain on slow drying rock is bad" do
      slots = [ slot("2026-06-16", 14, recent_rain_24h: 3.0, wind_direction: 0.0, wind_speed: 0.0) ]

      assert_equal Scoring::BAD, summarize(forecast(slots), :south, RockClass::SLOW)[:level]
    end

    test "recent rain with a wind from behind dries slowly, ok" do
      slots = [ slot("2026-06-16", 14, recent_rain_6h: 2.0, wind_direction: 0.0, wind_speed: 20.0) ]

      assert_equal Scoring::OK, summarize(forecast(slots), :south, RockClass::FAST)[:level]
    end

    test "recent rain with a side wind dries moderately, ok" do
      slots = [ slot("2026-06-16", 14, recent_rain_6h: 2.0, wind_direction: 90.0, wind_speed: 20.0) ]

      assert_equal Scoring::OK, summarize(forecast(slots), :south, RockClass::FAST)[:level]
    end

    test "slow drying rock uses the 24 h rain window" do
      slots = [ slot("2026-06-16", 14, recent_rain_6h: 0.0, recent_rain_24h: 5.0) ]

      assert_operator summarize(forecast(slots), :south, RockClass::FAST)[:score], :>, summarize(forecast(slots), :south, RockClass::SLOW)[:score]
    end

    # Fast reserved rock

    test "fast reserved rock without rain in 24 h scores like fast rock" do
      slots = [ slot("2026-06-16", 14) ]

      assert_in_delta summarize(forecast(slots), :south, RockClass::FAST)[:score], summarize(forecast(slots), :south, RockClass::FAST_RESERVED)[:score]
    end

    test "fast reserved rock takes the reserve penalty after rain older than 6 h" do
      slots = [ slot("2026-06-16", 14, temperature: 25.0, recent_rain_24h: 2.0) ]
      fast = summarize(forecast(slots), :south, RockClass::FAST)[:score]
      reserved = summarize(forecast(slots), :south, RockClass::FAST_RESERVED)[:score]

      assert_in_delta 8.5, fast
      assert_in_delta fast + ScoreWeights::FAST_RESERVED_PENALTY, reserved
    end

    test "fast reserved rock adds the reserve penalty to the recent rain one" do
      slots = [ slot("2026-06-16", 14, recent_rain_6h: 2.0, recent_rain_24h: 2.0, wind_direction: 90.0, wind_speed: 20.0) ]

      # 6 + 0.5 - 0.75 (2 mm x -0.5 x side 0.75) - 0.5 = 5.25
      assert_in_delta 5.25, summarize(forecast(slots), :south, RockClass::FAST_RESERVED)[:score]
    end

    test "fast reserved rock stays well above slow rock after rain" do
      slots = [ slot("2026-06-16", 14, recent_rain_6h: 1.0, recent_rain_24h: 3.0) ]

      assert_operator summarize(forecast(slots), :south, RockClass::FAST_RESERVED)[:score], :>, summarize(forecast(slots), :south, RockClass::SLOW)[:score]
    end

    # "Excellent conditions" bonuses

    test "heat wave: clear, dry, 38°C, no wind scores exactly 8.5" do
      summary = summarize(forecast([ slot("2026-06-16", 14, temperature: 38.0) ]), :south)

      assert_in_delta 8.5, summary[:score]
      assert_equal Scoring::GOOD, summary[:level]
    end

    test "ceiling without wind: clear, dry, ideal temperature scores 10" do
      assert_in_delta 10.0, summarize(forecast([ slot("2026-06-16", 14, temperature: 12.0) ]), :south)[:score]
    end

    test "perfect day with a facing drying wind saturates at 10" do
      slots = [ slot("2026-06-16", 14, temperature: 12.0, wind_direction: 180.0, wind_speed: 20.0) ]

      assert_in_delta 10.0, summarize(forecast(slots), :south, RockClass::FAST)[:score]
    end

    test "a 45 % precipitation probability cancels the excellence bonuses" do
      assert_in_delta 4.5, summarize(forecast([ slot("2026-06-16", 14, precipitation_probability: 45.0) ]), :south)[:score]
    end

    test "a dry storm (WMO 95, 0 mm) gets no bonus" do
      assert_operator summarize(forecast([ slot("2026-06-16", 14, weather_code: 95) ]), :south)[:score], :<, 2.0
    end

    test "recent rain also cancels the ideal temperature bonus" do
      slots = [ slot("2026-06-16", 14, recent_rain_6h: 2.0, wind_direction: 90.0, wind_speed: 20.0) ]

      assert_in_delta 5.75, summarize(forecast(slots), :south, RockClass::FAST)[:score]
    end

    test "ideal friction band is shifted by the orientation: 20°C gets the bonus on north, not on south" do
      slots = [ slot("2026-06-16", 14, temperature: 20.0) ]

      assert_in_delta 10.0, summarize(forecast(slots), :north)[:score]
      assert_in_delta 8.5, summarize(forecast(slots), :south)[:score]
    end

    test "strong wind removes the excellence bonuses" do
      # 6 + 0.5 - 1.5 = 5.0
      assert_in_delta 5.0, summarize(forecast([ slot("2026-06-16", 14, wind_speed: 70.0) ]), :south)[:score]
    end

    # Unknown face

    test "unknown face uses the raw temperature thresholds" do
      assert_in_delta 10.0, summarize(forecast([ slot("2026-06-16", 14, temperature: 5.0) ]), nil)[:score]
      assert_in_delta 8.5, summarize(forecast([ slot("2026-06-16", 14, temperature: 19.0) ]), nil)[:score]
      assert_in_delta 5.5, summarize(forecast([ slot("2026-06-16", 14, temperature: 0.0) ]), nil)[:score]
    end

    test "unknown face never gets the drying wind" do
      slots = [ slot("2026-06-16", 14, recent_rain_6h: 2.0, wind_direction: 180.0, wind_speed: 20.0) ]

      # 6 + 0.5 - 1.0 (2 mm x -0.5 x sheltered 1.0) = 5.5
      assert_in_delta 5.5, summarize(forecast(slots), nil, RockClass::FAST)[:score]
    end

    test "unknown face summary has no orientation" do
      assert_nil summarize(forecast([ slot("2026-06-16", 14) ]), nil)[:orientation]
      assert_equal "south", summarize(forecast([ slot("2026-06-16", 14) ]), :south)[:orientation]
    end

    # Timezone

    test "Paris 11h slot (9h UTC) is in the past" do
      summary = summarize(forecast([ slot("2026-06-15", 11) ]), :south)

      assert_unscored summary
      assert_nil summary[:next_good_window]
    end

    test "Paris 14h slot (12h UTC) is in the future" do
      assert_equal Scoring::GOOD, summarize(forecast([ slot("2026-06-15", 14) ]), :south)[:level]
    end

    test "the same local hour is in the future at UTC+0" do
      assert_equal Scoring::GOOD, summarize(forecast([ slot("2026-06-15", 11) ], timezone: "GMT", utc_offset_seconds: 0), :south)[:level]
    end

    test "a western offset shifts the local slots later" do
      # UTC-4: local 7h on 15/06 = 11h UTC, in the future; local 7h on 18/06 = 11h UTC, after cutoff
      assert_equal Scoring::GOOD, summarize(forecast([ slot("2026-06-15", 7) ], timezone: "America/New_York", utc_offset_seconds: -14_400), :south)[:level]
      assert_unscored summarize(forecast([ slot("2026-06-18", 7) ], timezone: "America/New_York", utc_offset_seconds: -14_400), :south)
    end

    test "horizon of 168 h includes a slot at day 4 excluded at 72 h" do
      slots = forecast([ slot("2026-06-19", 14) ])

      assert_unscored summarize(slots, :south, RockClass::SLOW, 72)
      assert_equal Scoring::GOOD, summarize(slots, :south, RockClass::SLOW, 168)[:level]
    end

    # Daily detail

    test "days group the scored slots by local date with parallel hourly arrays" do
      slots = [
        slot("2026-06-15", 19),
        slot("2026-06-15", 20, precipitation: 1.0, precipitation_probability: 80.0, weather_code: 61),
        slot("2026-06-16", 7, temperature: 1.0 / 3, wind_speed: 12.5, wind_direction: 270.0)
      ]
      days = Summary.days(Summary.score_slots(forecast(slots), rock_class: RockClass::SLOW, orientation: :south, now: NOW))

      assert_equal %w[2026-06-15 2026-06-16], days.pluck(:date)
      assert_equal(
        {
          date: "2026-06-15",
          score: 10.0,
          level: Scoring::GOOD,
          hours: [ 19, 20 ],
          scores: [ 10.0, 0.5 ],
          levels: [ Scoring::GOOD, Scoring::BAD ],
          temperature: [ 15.0, 15.0 ],
          precipitation: [ 0.0, 1.0 ],
          precipitation_probability: [ 0.0, 80.0 ],
          wind_speed: [ 0.0, 0.0 ],
          wind_direction: [ 0.0, 0.0 ],
          weather_code: [ 0, 61 ]
        },
        days[0]
      )
      # 6 + 0.5 + 2.0 (dry, 1/3 °C is above the 0 °C south threshold): rounded to 2 decimals
      assert_in_delta 8.5, days[1][:score], 1e-12
      assert_equal [ 12.5 ], days[1][:wind_speed]
    end

    test "day level is computed on the unrounded score" do
      # 6 + 0.5 - 1.5 x 0.336 mm x 1.0 (west face, wind from the east) = 5.996, shown as 6.0
      slots = [ slot("2026-06-16", 14, recent_rain_24h: 0.336, wind_direction: 90.0) ]
      day = Summary.days(Summary.score_slots(forecast(slots), rock_class: RockClass::SLOW, orientation: :west, now: NOW)).sole

      assert_in_delta 6.0, day[:score], 1e-12
      assert_equal Scoring::OK, day[:level]
      assert_equal [ Scoring::OK ], day[:levels]
    end

    test "no scored slot gives no day" do
      assert_empty Summary.days([])
    end

    # DST change
    #
    # Open-Meteo applies the offset valid at request time to the whole series.
    # Requested on Saturday 24/10/2026 (CEST, UTC+2), the labels keep UTC+2
    # after the switch to CET on Sunday: "2026-10-26T08:00" is 7h in Paris.
    # Fixture: every label carries its own label hour as temperature, storms
    # everywhere but on the 26/10 labels 08h to 21h (Paris 7h to 20h).

    test "daylight, days and good window use the wall-clock time across a DST change" do
      labels = (24..27).flat_map { |day| (0..23).map { |hour| format("2026-10-%<day>02dT%<hour>02d:00", day: day, hour: hour) } }
      sunny = ->(label) { label.start_with?("2026-10-26") && label[11, 2].to_i.between?(8, 21) }
      json = {
        "timezone" => "Europe/Paris",
        "timezone_abbreviation" => "CEST",
        "utc_offset_seconds" => 7200,
        "hourly" => {
          "time" => labels,
          "temperature_2m" => labels.map { |label| label[11, 2].to_f },
          "wind_speed_10m" => [ 0.0 ] * labels.size,
          "precipitation" => [ 0.0 ] * labels.size,
          "weather_code" => labels.map { |label| sunny.call(label) ? 0 : 95 }
        }
      }
      forecast = Forecast.from_open_meteo(json)
      now = Time.utc(2026, 10, 24, 10) # Paris 12h, CEST
      scored = Summary.score_slots(forecast, rock_class: RockClass::FAST, orientation: nil, now: now, horizon_hours: 72)
      days = Summary.days(scored).index_by { |day| day[:date] }

      # Before the change, labels and wall clock agree
      assert_equal (13..20).to_a, days["2026-10-24"][:hours]
      assert_equal (13..20).map(&:to_f), days["2026-10-24"][:temperature]
      # After it, Paris 7h to 20h are the slots labelled 08h to 21h
      assert_equal (7..20).to_a, days["2026-10-26"][:hours]
      assert_equal (8..21).map(&:to_f), days["2026-10-26"][:temperature]
      assert_equal({ date: "2026-10-26", start_hour: 7, end_hour: 21, sunrise: nil, sunset: nil }, Summary.for_face(forecast, rock_class: RockClass::FAST, orientation: nil, now: now)[:next_good_window])
    end

    private

    def assert_unscored(summary)
      assert_nil summary[:score]
      assert_nil summary[:level]
    end

    def summarize(forecast, orientation, rock_class = RockClass::SLOW, horizon_hours = 72)
      Summary.for_face(forecast, rock_class: rock_class, orientation: orientation, now: NOW, horizon_hours: horizon_hours)
    end

    def forecast(slots, timezone: "Europe/Paris", utc_offset_seconds: 7200)
      Forecast.new(slots: slots, timezone: timezone, timezone_abbreviation: nil, utc_offset_seconds: utc_offset_seconds, elevation: nil)
    end

    # Neutral slot: fine weather, 15°C, no rain.
    def slot(date, hour, **attributes)
      defaults = {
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
      Slot.new(date: date, hour: hour, **defaults.merge(attributes))
    end
  end
end
