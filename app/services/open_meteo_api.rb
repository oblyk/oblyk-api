# frozen_string_literal: true

class OpenMeteoApi
  FORECAST_URL = "https://api.open-meteo.com/v1/forecast"
  HOURLY_VARIABLES = %w[
    temperature_2m
    wind_speed_10m
    wind_direction_10m
    precipitation
    precipitation_probability
    weather_code
  ].freeze
  # Sunrise and sunset bound the daylight slots (CragWeather::Summary).
  DAILY_VARIABLES = %w[sunrise sunset].freeze
  # 4 forecast days cover the 72 h horizon whatever the current hour;
  # 2 past days feed the 24 h recent rain lookback of the first slots.
  FORECAST_DAYS = 4
  PAST_DAYS = 2
  # Forecasts barely move within a few hours; a longer cache keeps the free
  # tier quota (about 10,000 calls a day) safe from crawlers.
  CACHE_EXPIRES_IN = 3 * 3600 # seconds
  TIMEOUT = 5 # seconds
  # Open-Meteo data is licensed under CC BY 4.0: the attribution must be displayed.
  ATTRIBUTION = { name: "Open-Meteo.com", url: "https://open-meteo.com/", license: "CC BY 4.0" }.freeze

  # Hourly forecast around a point, cached per point rounded to 4 decimals (~11 m).
  #
  # @param [Numeric] latitude
  # @param [Numeric] longitude
  # @param [Numeric, nil] elevation in meters, used by Open-Meteo for statistical downscaling
  # @return [Hash, nil] parsed response (string keys), nil when Open-Meteo fails (never cached)
  def self.forecast(latitude:, longitude:, elevation: nil)
    key = format("open_meteo/forecast/%<latitude>.4f,%<longitude>.4f", latitude: latitude.to_f, longitude: longitude.to_f)
    key += "/#{elevation.to_f.round}" if elevation

    Rails.cache.fetch(key, expires_in: CACHE_EXPIRES_IN, skip_nil: true) do
      fetch_forecast(latitude, longitude, elevation)
    end
  end

  def self.fetch_forecast(latitude, longitude, elevation)
    params = {
      latitude: latitude.to_f,
      longitude: longitude.to_f,
      hourly: HOURLY_VARIABLES.join(","),
      daily: DAILY_VARIABLES.join(","),
      forecast_days: FORECAST_DAYS,
      past_days: PAST_DAYS,
      timezone: "auto"
    }
    params[:elevation] = elevation.to_f if elevation

    request = RestClient::Request.execute(
      method: :get,
      url: FORECAST_URL,
      headers: { params: params, accept: :json },
      timeout: TIMEOUT
    )
    return if request.code != 200

    json = JSON.parse(request.body)
    json if json.dig("hourly", "time").is_a?(Array)
  rescue StandardError => e
    RorVsWild.record_error(e)
    nil
  end
  private_class_method :fetch_forecast
end
