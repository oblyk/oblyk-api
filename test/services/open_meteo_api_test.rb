# frozen_string_literal: true

require "test_helper"

class OpenMeteoApiTest < ActiveSupport::TestCase
  FakeResponse = Struct.new(:code, :body)

  BODY = {
    timezone: "Europe/Paris",
    timezone_abbreviation: "CET",
    utc_offset_seconds: 3600,
    elevation: 540.0,
    hourly: {
      time: %w[2026-11-17T00:00 2026-11-17T01:00 2026-11-17T02:00],
      temperature_2m: [ 15.0, 16.0, 14.0 ],
      wind_speed_10m: [ 10.0, 12.0, 8.0 ],
      precipitation: [ 0.0, 0.0, 0.0 ],
      weather_code: [ 0, 0, 0 ]
    }
  }.to_json

  test "forecast requests Open-Meteo and returns the parsed response" do
    calls = []
    execute = lambda do |**options|
      calls << options
      FakeResponse.new(200, BODY)
    end

    RestClient::Request.stub :execute, execute do
      json = OpenMeteoApi.forecast(latitude: "45.123", longitude: 5.456)

      assert_equal "Europe/Paris", json["timezone"]
      assert_equal 3, CragWeather::Forecast.from_open_meteo(json).slots.size
    end

    assert_equal 1, calls.size
    assert_equal :get, calls[0][:method]
    assert_equal "https://api.open-meteo.com/v1/forecast", calls[0][:url]
    assert_equal OpenMeteoApi::TIMEOUT, calls[0][:timeout]
    assert_equal :json, calls[0][:headers][:accept]
    assert_equal(
      {
        latitude: 45.123,
        longitude: 5.456,
        hourly: "temperature_2m,wind_speed_10m,wind_direction_10m,precipitation,precipitation_probability,weather_code",
        daily: "sunrise,sunset",
        forecast_days: 4,
        past_days: 2,
        timezone: "auto"
      },
      calls[0][:headers][:params]
    )
  end

  test "forecast sends the elevation when known" do
    params = nil
    execute = lambda do |**options|
      params = options[:headers][:params]
      FakeResponse.new(200, BODY)
    end

    RestClient::Request.stub :execute, execute do
      OpenMeteoApi.forecast(latitude: 45.123, longitude: 5.456, elevation: "812.4")
    end

    assert_in_delta 812.4, params[:elevation]
  end

  test "forecast returns nil when API returns non-200 code" do
    RestClient::Request.stub :execute, FakeResponse.new(404, "") do
      assert_nil OpenMeteoApi.forecast(latitude: 45.123, longitude: 5.456)
    end
  end

  test "forecast returns nil and records the error when API call raises" do
    error = StandardError.new("timeout")
    recorded = []
    RestClient::Request.stub :execute, ->(**_options) { raise error } do
      RorVsWild.stub :record_error, ->(exception) { recorded << exception } do
        assert_nil OpenMeteoApi.forecast(latitude: 45.123, longitude: 5.456)
      end
    end

    assert_equal [ error ], recorded
  end

  test "cache lasts three hours" do
    assert_equal 10_800, OpenMeteoApi::CACHE_EXPIRES_IN
  end

  test "forecast returns nil when hourly time is missing" do
    RestClient::Request.stub :execute, FakeResponse.new(200, { hourly: {} }.to_json) do
      assert_nil OpenMeteoApi.forecast(latitude: 45.123, longitude: 5.456)
    end
  end

  test "forecast returns nil when the body is not a JSON object" do
    RestClient::Request.stub :execute, FakeResponse.new(200, "[]") do
      assert_nil OpenMeteoApi.forecast(latitude: 45.123, longitude: 5.456)
    end
  end

  test "forecast is cached one hour under a key rounded to 4 decimals" do
    cache = Minitest::Mock.new
    cache.expect :fetch, { "cached" => true }, [ "open_meteo/forecast/48.7166,2.3000" ], expires_in: OpenMeteoApi::CACHE_EXPIRES_IN, skip_nil: true

    Rails.stub :cache, cache do
      assert_equal({ "cached" => true }, OpenMeteoApi.forecast(latitude: 48.71664799, longitude: 2.30001))
    end

    assert_mock cache
  end

  test "forecast cache key includes the rounded elevation" do
    cache = Minitest::Mock.new
    cache.expect :fetch, nil, [ "open_meteo/forecast/48.7166,2.3000/812" ], expires_in: OpenMeteoApi::CACHE_EXPIRES_IN, skip_nil: true

    Rails.stub :cache, cache do
      OpenMeteoApi.forecast(latitude: 48.7166, longitude: 2.3, elevation: 812.4)
    end

    assert_mock cache
  end

  test "second identical call within the hour does not request again" do
    calls = 0
    execute = lambda do |**_options|
      calls += 1
      FakeResponse.new(200, BODY)
    end

    Rails.stub :cache, ActiveSupport::Cache::MemoryStore.new do
      RestClient::Request.stub :execute, execute do
        first = OpenMeteoApi.forecast(latitude: 48.71664799, longitude: 2.30001)
        second = OpenMeteoApi.forecast(latitude: 48.7166, longitude: 2.3000)

        assert_equal first, second
      end
    end

    assert_equal 1, calls
  end

  test "failures are not cached" do
    calls = 0
    execute = lambda do |**_options|
      calls += 1
      raise StandardError if calls == 1

      FakeResponse.new(200, BODY)
    end

    Rails.stub :cache, ActiveSupport::Cache::MemoryStore.new do
      RestClient::Request.stub :execute, execute do
        assert_nil OpenMeteoApi.forecast(latitude: 45.1, longitude: 5.4)
        assert_not_nil OpenMeteoApi.forecast(latitude: 45.1, longitude: 5.4)
      end
    end

    assert_equal 2, calls
  end
end
