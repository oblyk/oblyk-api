# frozen_string_literal: true

require "test_helper"

class RackAttackTest < ActionDispatch::IntegrationTest
  test "should block paths requested by scanners" do
    %w[/wp-login.php /.env /.git/config /index.php].each do |path|
      get path

      assert_response :forbidden, path
    end
  end

  test "should not block regular paths" do
    get api_v1_crag_url(crags(:rocher_des_aures)), headers: api_access_token_headers

    assert_response :success
  end

  test "should throttle requests by ip" do
    freeze_time do
      with_rate_limit_store do
        exhaust_limit("1.2.3.4")

        get_figures("1.2.3.4")

        assert_response :too_many_requests
        assert_equal "too_many_requests", response.parsed_body["code_error"]
        assert_predicate response.headers["retry-after"].to_i, :positive?

        get_figures("5.6.7.8")

        assert_response :success
      end
    end
  end

  test "should not throttle stripe webhooks" do
    freeze_time do
      with_rate_limit_store do
        exhaust_limit("1.2.3.4")

        post "/services/stripes/webhook", env: { "REMOTE_ADDR" => "1.2.3.4" }

        assert_not_equal 429, response.status
      end
    end
  end

  private

  # Fill the counter directly, rather than sending a thousand requests
  def exhaust_limit(ip)
    Rack::Attack::REQUESTS_PER_MINUTE.times do
      Rack::Attack.cache.count("requests/ip:#{ip}", 1.minute.to_i)
    end
  end

  def get_figures(ip)
    get api_v1_figures_url, headers: api_access_token_headers, env: { "REMOTE_ADDR" => ip }
  end
end
