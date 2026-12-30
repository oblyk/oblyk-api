# frozen_string_literal: true

module CragWeather
  # Best score, good hours, mean score and first good window of one face over
  # the next daylight hours.
  #
  # Dates and hours are wall-clock times in the forecast timezone
  # (Forecast#local_time), never the Open-Meteo labels, which ignore DST.
  module Summary
    # A slot counts as daylight when at least this much of its hour lies
    # between sunrise and sunset: civil twilight lights the rest of the hour,
    # and the winter sunrise hour (sunrise at 8h06, 8h slot kept) is not lost.
    MIN_DAYLIGHT_MINUTES_PER_SLOT = 30
    # Daylight hours of a date without sunrise and sunset: slots starting
    # between these local hours, both included.
    FALLBACK_FIRST_HOUR = 7
    FALLBACK_LAST_HOUR = 20
    HORIZON_HOURS = 72

    module_function

    # @param [CragWeather::Forecast] forecast
    # @param [Symbol] rock_class
    # @param [Symbol, nil] orientation nil when the face is unknown
    # @param [Time] now
    # @param [Integer] horizon_hours
    # @return [Hash] { orientation:, score:, level:, good_hours:, mean_score:, next_good_window: };
    #   score, level and mean_score are nil when no slot can be scored.
    #   score is the best slot, which saturates at the maximum as soon as one
    #   slot is perfect: good_hours (count of good slots) and mean_score tell
    #   faces apart.
    def for_face(forecast, rock_class:, orientation:, now:, horizon_hours: HORIZON_HOURS)
      scored = score_slots(forecast, rock_class: rock_class, orientation: orientation, now: now, horizon_hours: horizon_hours)
      scores = scored.map { |_slot, score, _local| score }
      best_score = scores.max

      {
        orientation: orientation&.to_s,
        score: best_score,
        level: best_score && Scoring.level(best_score),
        good_hours: scores.count { |score| score >= ScoreWeights::THRESHOLD_GOOD },
        mean_score: scores.empty? ? nil : scores.sum / scores.size,
        next_good_window: first_good_window(scored, forecast)
      }
    end

    # @return [Array<Array(CragWeather::Slot, Float, ActiveSupport::TimeWithZone)>]
    #   upcoming daylight slots with their score and local start
    def score_slots(forecast, rock_class:, orientation:, now:, horizon_hours: HORIZON_HOURS)
      upcoming_daylight_slots(forecast, now, horizon_hours).map do |slot, local|
        [ slot, Scoring.score_slot(slot, rock_class: rock_class, orientation: orientation), local ]
      end
    end

    # Complete daylight slots (see daylight_slot?) strictly after now and
    # before now + horizon_hours.
    #
    # @return [Array<Array(CragWeather::Slot, ActiveSupport::TimeWithZone)>]
    def upcoming_daylight_slots(forecast, now, horizon_hours)
      cutoff = now + (horizon_hours * 3600)
      forecast.slots.filter_map do |slot|
        next unless slot.complete

        starts_at = forecast.starts_at(slot)
        next unless starts_at > now && starts_at < cutoff

        local = forecast.local_time(slot)
        [ slot, local ] if daylight_slot?(forecast, slot, local)
      end
    end

    # At least MIN_DAYLIGHT_MINUTES_PER_SLOT of the slot hour between sunrise
    # and sunset; between FALLBACK_FIRST_HOUR and FALLBACK_LAST_HOUR local time
    # when the date has no sunrise and sunset.
    def daylight_slot?(forecast, slot, local)
      sun = forecast.daylight[local.to_date.iso8601]
      return local.hour.between?(FALLBACK_FIRST_HOUR, FALLBACK_LAST_HOUR) if sun.nil?

      starts_at = forecast.starts_at(slot)
      overlap = [ starts_at + 3600, sun[:sunset] ].min - [ starts_at, sun[:sunrise] ].max
      overlap >= MIN_DAYLIGHT_MINUTES_PER_SLOT * 60
    end

    # One entry per local date, hourly values as parallel arrays (Open-Meteo
    # layout) to keep the payload small.
    #
    # @param [Array<Array(CragWeather::Slot, Float, ActiveSupport::TimeWithZone)>] scored output of score_slots
    # @return [Array<Hash>]
    def days(scored)
      scored.group_by { |_slot, _score, local| local.to_date.iso8601 }.map do |date, day|
        slots = day.map(&:first)
        scores = day.map { |_slot, score, _local| score }
        best_score = scores.max

        {
          date: date,
          score: best_score.round(2),
          level: Scoring.level(best_score),
          hours: day.map { |_slot, _score, local| local.hour },
          scores: scores.map { |score| score.round(2) },
          levels: scores.map { |score| Scoring.level(score) },
          temperature: slots.map(&:temperature),
          precipitation: slots.map(&:precipitation),
          precipitation_probability: slots.map(&:precipitation_probability),
          wind_speed: slots.map(&:wind_speed),
          wind_direction: slots.map(&:wind_direction),
          weather_code: slots.map(&:weather_code)
        }
      end
    end

    # First run of consecutive good slots. Only daylight slots are scored, so
    # 20h and 7h the next day are neighbours in the list: a window is only
    # extended to the next local hour of the same date, never across the night.
    #
    # sunrise and sunset (ISO 8601, forecast timezone, nil when unknown) let a
    # client show the real end of a window that runs past sunset (16h-17h32):
    # a slot is kept with only MIN_DAYLIGHT_MINUTES_PER_SLOT of daylight.
    #
    # @return [Hash, nil] { date:, start_hour:, end_hour:, sunrise:, sunset: } (end_hour exclusive)
    def first_good_window(scored, forecast)
      window = nil
      scored.each do |_slot, score, local|
        good = score >= ScoreWeights::THRESHOLD_GOOD
        if window.nil?
          window = [ local, local ] if good
        elsif good && local.to_date == window.last.to_date && local.hour == window.last.hour + 1
          window[1] = local
        else
          break
        end
      end
      return if window.nil?

      date = window.first.to_date.iso8601
      sun = forecast.daylight[date]
      {
        date: date,
        start_hour: window.first.hour,
        end_hour: window.last.hour + 1,
        sunrise: sun && forecast.to_local(sun[:sunrise]).iso8601,
        sunset: sun && forecast.to_local(sun[:sunset]).iso8601
      }
    end
  end
end
