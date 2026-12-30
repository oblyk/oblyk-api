# frozen_string_literal: true

module CragWeather
  # Hourly forecast of one location.
  #
  # utc_offset_seconds is the offset valid when Open-Meteo answered, applied
  # to the whole series: the time strings ignore DST changes within the range,
  # so the wall-clock time of a slot is given by local_time, not by its label.
  #
  # daylight maps a local date ("2026-12-30") to its sunrise and sunset as UTC
  # Times ({ sunrise:, sunset: }); a date is absent when Open-Meteo gave no
  # usable value for it.
  Forecast = Data.define(:slots, :timezone, :timezone_abbreviation, :utc_offset_seconds, :elevation, :daylight) do
    def initialize(slots:, timezone:, timezone_abbreviation:, utc_offset_seconds:, elevation:, daylight: {})
      super
    end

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

      utc_offset_seconds = json["utc_offset_seconds"].to_i
      new(
        slots: slots,
        timezone: json["timezone"],
        timezone_abbreviation: json["timezone_abbreviation"],
        utc_offset_seconds: utc_offset_seconds,
        elevation: json["elevation"],
        daylight: daylight_from_open_meteo(json["daily"], utc_offset_seconds)
      )
    end

    # Sunrise and sunset per local date. Labels carry the response offset, like
    # the hourly ones. A date whose sunrise or sunset is missing, unreadable or
    # not in order is left out: its slots fall back on the fixed daylight hours.
    #
    # @return [Hash{String => Hash}] date => { sunrise:, sunset: } (UTC Times)
    def self.daylight_from_open_meteo(daily, utc_offset_seconds)
      return {} unless daily.is_a?(Hash)

      sunrises = Array(daily["sunrise"])
      sunsets = Array(daily["sunset"])
      Array(daily["time"]).each_with_index.each_with_object({}) do |(date, index), daylight|
        sunrise = label_to_utc(sunrises[index], utc_offset_seconds)
        sunset = label_to_utc(sunsets[index], utc_offset_seconds)
        next if date.nil? || sunrise.nil? || sunset.nil? || sunset <= sunrise

        daylight[date] = { sunrise: sunrise, sunset: sunset }
      end
    end

    # "2026-12-30T08:06" (offset of the response) to a UTC Time, nil when unreadable.
    def self.label_to_utc(label, utc_offset_seconds)
      match = /\A(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})/.match(label.to_s)
      return if match.nil?

      Time.utc(*match.captures.map(&:to_i)) - utc_offset_seconds
    rescue ArgumentError
      nil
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
      to_local(starts_at(slot))
    end

    # A UTC Time in the forecast timezone, DST included; the fixed response
    # offset when the timezone is unknown.
    def to_local(time)
      zone = timezone && ActiveSupport::TimeZone[timezone]
      zone ? time.in_time_zone(zone) : time.getlocal(utc_offset_seconds)
    end
  end
end
