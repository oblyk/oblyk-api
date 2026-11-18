# frozen_string_literal: true

module CragWeather
  # Hourly forecast of one location.
  #
  # utc_offset_seconds is the offset valid when Open-Meteo answered, applied
  # to the whole series: the time strings ignore DST changes within the range,
  # so the wall-clock time of a slot is given by local_time, not by its label.
  Forecast = Data.define(:slots, :timezone, :timezone_abbreviation, :utc_offset_seconds, :elevation) do
    # @param [Hash] json parsed Open-Meteo /v1/forecast response (string keys)
    # @return [CragWeather::Forecast]
    def self.from_open_meteo(json)
      hourly = json["hourly"] || {}
      series = ->(name) { Array(hourly[name]) }

      times = series.call("time")
      temperatures = series.call("temperature_2m")
      wind_speeds = series.call("wind_speed_10m")
      wind_directions = series.call("wind_direction_10m")
      precipitations = series.call("precipitation")
      probabilities = series.call("precipitation_probability")
      weather_codes = series.call("weather_code")

      # Missing or null precipitation counts as dry in the recent rain sums,
      # but makes its own slot incomplete (see Slot#complete).
      rain = precipitations.map(&:to_f)

      slots = times.each_with_index.filter_map do |time, index|
        next if time.nil?

        required = [ temperatures[index], precipitations[index], wind_speeds[index], weather_codes[index] ]
        Slot.new(
          date: time[0, 10],
          hour: time[11, 2].to_i,
          temperature: temperatures[index].to_f,
          wind_speed: wind_speeds[index].to_f,
          wind_direction: wind_directions[index].to_f,
          precipitation: precipitations[index].to_f,
          precipitation_probability: probabilities[index].to_f,
          weather_code: weather_codes[index].to_i,
          recent_rain_6h: recent_rain(rain, index, ScoreWeights::RECENT_RAIN_LOOKBACK_FAST),
          recent_rain_24h: recent_rain(rain, index, ScoreWeights::RECENT_RAIN_LOOKBACK_SLOW),
          complete: required.none?(&:nil?)
        )
      end

      new(
        slots: slots,
        timezone: json["timezone"],
        timezone_abbreviation: json["timezone_abbreviation"],
        utc_offset_seconds: json["utc_offset_seconds"].to_i,
        elevation: json["elevation"]
      )
    end

    # Sum of the precipitation of the `hours` slots before index.
    def self.recent_rain(rain, index, hours)
      start = [ 0, index - hours ].max
      rain[start...index].sum(0.0)
    end

    # Start of a slot as a UTC Time (slot date and hour are the Open-Meteo labels).
    def starts_at(slot)
      year, month, day = slot.date.split("-").map(&:to_i)
      Time.utc(year, month, day, slot.hour) - utc_offset_seconds
    end

    # Wall-clock start of a slot in the forecast timezone, DST included
    # (ActiveSupport); the fixed response offset when the timezone is unknown.
    def local_time(slot)
      zone = timezone && ActiveSupport::TimeZone[timezone]
      zone ? starts_at(slot).in_time_zone(zone) : starts_at(slot).getlocal(utc_offset_seconds)
    end
  end
end
