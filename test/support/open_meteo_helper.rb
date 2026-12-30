# frozen_string_literal: true

# Fake Open-Meteo /v1/forecast responses, so no test reaches the network.
module OpenMeteoHelper
  FakeResponse = Struct.new(:code, :body)

  # Hourly response in Paris summer time (UTC+2), fine weather unless overridden.
  #
  # @param [Range<Date>] dates local dates covered, 24 slots each
  # @param [Array(String, String), nil] sun local sunrise and sunset of every
  #   date, nil to leave the daily block out. The default keeps the 7h to 20h
  #   daylight slots: 6h and 21h get 15 minutes of daylight, under the 30 needed.
  # @param [Hash{String => Proc}] overrides hourly series name => ->(time_string) { value }
  # @return [Hash] string keys, as parsed from the API
  def open_meteo_response(dates:, sun: %w[06:45 21:15], **overrides)
    times = dates.flat_map { |date| (0..23).map { |hour| format("%<date>sT%<hour>02d:00", date: date.iso8601, hour: hour) } }
    defaults = {
      "temperature_2m" => ->(_time) { 15.0 },
      "wind_speed_10m" => ->(_time) { 5.0 },
      "wind_direction_10m" => ->(_time) { 180.0 },
      "precipitation" => ->(_time) { 0.0 },
      "precipitation_probability" => ->(_time) { 0.0 },
      "weather_code" => ->(_time) { 0 }
    }
    hourly = defaults.merge(overrides.transform_keys(&:to_s)).transform_values { |value| times.map(&value) }

    response = {
      "timezone" => "Europe/Paris",
      "timezone_abbreviation" => "CEST",
      "utc_offset_seconds" => 7200,
      "elevation" => 713.0,
      "hourly" => { "time" => times }.merge(hourly)
    }
    return response if sun.nil?

    days = dates.map(&:iso8601)
    response.merge(
      "daily" => {
        "time" => days,
        "sunrise" => days.map { |day| "#{day}T#{sun[0]}" },
        "sunset" => days.map { |day| "#{day}T#{sun[1]}" }
      }
    )
  end

  # Runs the block with RestClient::Request.execute answering `response`
  # (a Hash sent as a JSON body, or a lambda receiving the request options).
  def stub_open_meteo(response, &)
    execute = response.respond_to?(:call) ? response : ->(**_options) { FakeResponse.new(200, response.to_json) }
    RestClient::Request.stub(:execute, execute, &)
  end
end
