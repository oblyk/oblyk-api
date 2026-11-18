# frozen_string_literal: true

module CragWeather
  # One forecast hour. Wind speed in km/h, wind direction in meteorological
  # degrees (where the wind comes from), precipitation in mm over the hour.
  #
  # complete is false when a series the score relies on (temperature,
  # precipitation, wind speed, weather code) is missing or null for this hour:
  # such a slot is never scored, rather than scored as dry and calm.
  Slot = Data.define(
    :date,
    :hour,
    :temperature,
    :wind_speed,
    :wind_direction,
    :precipitation,
    :precipitation_probability,
    :weather_code,
    :recent_rain_6h,
    :recent_rain_24h,
    :complete
  ) do
    # Rain accumulated over the lookback window of the rock class.
    def recent_rain(rock_class)
      rock_class == RockClass::SLOW ? recent_rain_24h : recent_rain_6h
    end
  end
end
