# frozen_string_literal: true

module CragWeather
  # Additive weighted score of one forecast slot, on [0, 10].
  # Ported from the Almost Blue Android app (WeatherLogic.kt); all weights live in ScoreWeights.
  module Scoring
    WMO_CODES_STORM = [ 95, 96, 99 ].freeze
    WMO_CODES_SNOW = [ 71, 73, 75, 77, 85, 86 ].freeze
    WMO_CODES_HEAVY_RAIN = [ 55, 57, 63, 65, 67, 81, 82 ].freeze
    WMO_CODES_CLEAR = [ 0, 1 ].freeze
    WMO_CODES_BAD = (WMO_CODES_STORM + WMO_CODES_SNOW + WMO_CODES_HEAVY_RAIN).freeze

    GOOD = "good"
    OK = "ok"
    BAD = "bad"

    module_function

    # @param [CragWeather::Slot] slot
    # @param [Symbol] rock_class one of RockClass::RANKING
    # @param [Symbol, nil] orientation one of Orientation::ALL; nil when the face is unknown:
    #   no temperature adjustment, wind exposure considered sheltered, no drying wind bonus
    # @return [Float]
    def score_slot(slot, rock_class:, orientation: nil)
      weights = ScoreWeights
      score = weights::BASE

      # 1. Active precipitation, otherwise WMO category (mutually exclusive, worst first)
      if slot.precipitation > weights::MAX_PRECIP
        score += weights::PRECIP_ACTIVE_PER_MM * slot.precipitation
      else
        score += wmo_adjustment(slot.weather_code)
      end

      # 2. Precipitation probability
      if slot.precipitation_probability >= weights::PRECIP_PROB_HIGH_THRESHOLD
        score += weights::PRECIP_PROB_HIGH
      elsif slot.precipitation_probability >= weights::PRECIP_PROB_WARN_THRESHOLD
        score += weights::PRECIP_PROB_WARN
      end

      # 3. Effective temperature, threshold shifted by the orientation
      temp_adjust = orientation ? Orientation::TEMP_ADJUST.fetch(orientation) : 0.0
      min_temp = weights::MIN_TEMP + temp_adjust
      score -= (min_temp - slot.temperature) * weights::TEMP_COLD_PER_DEG if slot.temperature < min_temp

      # 4. Strong wind
      score += weights::WIND_STRONG_PENALTY if slot.wind_speed > weights::WIND_STRONG_THRESHOLD

      # 5. Recent rain x wind exposure, window and severity depending on the rock
      exposure = orientation ? Orientation.wind_exposure(slot.wind_direction, orientation) : Orientation::SHELTERED
      drying_wind = exposure == Orientation::EXPOSED && slot.wind_speed >= weights::MIN_WIND_DRYING
      recent_rain = slot.recent_rain(rock_class)
      if recent_rain.positive?
        score += RockClass.recent_rain_per_mm(rock_class) * recent_rain * exposure_multiplier(exposure, drying_wind)
      elsif slot.precipitation.zero? && drying_wind
        score += weights::WIND_DRYING_BONUS
      end

      # 6. Fragile or slippery rock after any rain of the last 24 hours
      score += weights::FAST_RESERVED_PENALTY if rock_class == RockClass::FAST_RESERVED && slot.recent_rain_24h.positive?

      # 7. "Excellent conditions" bonuses, only when no penalty was triggered
      # and the rock is dry: what separates 8-10 from a merely fine slot (~6.5)
      clean = slot.precipitation.zero? &&
              WMO_CODES_BAD.exclude?(slot.weather_code) &&
              slot.precipitation_probability < weights::PRECIP_PROB_WARN_THRESHOLD &&
              slot.wind_speed <= weights::WIND_STRONG_THRESHOLD &&
              slot.temperature >= min_temp &&
              recent_rain.zero?
      if clean
        score += weights::DRY_STREAK_BONUS
        ideal_range = (weights::TEMP_IDEAL_MIN + temp_adjust)..(weights::TEMP_IDEAL_MAX + temp_adjust)
        score += weights::TEMP_IDEAL_BONUS if ideal_range.cover?(slot.temperature)
      end

      score.clamp(weights::SCORE_MIN, weights::SCORE_MAX)
    end

    # @param [Float] score
    # @return [String] good, ok or bad
    def level(score)
      if score >= ScoreWeights::THRESHOLD_GOOD
        GOOD
      elsif score >= ScoreWeights::THRESHOLD_OK
        OK
      else
        BAD
      end
    end

    def wmo_adjustment(weather_code)
      if WMO_CODES_STORM.include?(weather_code)
        ScoreWeights::WMO_STORM_PENALTY
      elsif WMO_CODES_SNOW.include?(weather_code)
        ScoreWeights::WMO_SNOW_PENALTY
      elsif WMO_CODES_HEAVY_RAIN.include?(weather_code)
        ScoreWeights::WMO_HEAVY_RAIN_PENALTY
      elsif WMO_CODES_CLEAR.include?(weather_code)
        ScoreWeights::WMO_CLEAR_BONUS
      else
        0.0
      end
    end

    def exposure_multiplier(exposure, drying_wind)
      case exposure
      when Orientation::EXPOSED
        drying_wind ? ScoreWeights::EXPOSURE_EXPOSED_STRONG : ScoreWeights::EXPOSURE_EXPOSED_WEAK
      when Orientation::SIDE
        ScoreWeights::EXPOSURE_SIDE
      else
        ScoreWeights::EXPOSURE_SHELTERED
      end
    end
  end
end
