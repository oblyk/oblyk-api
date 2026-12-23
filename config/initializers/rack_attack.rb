# frozen_string_literal: true

# Coarse protection applied before the request reaches the router.
# Fine-grained limits (sign in, passwords) are declared with `rate_limit` in the controllers.
# Counters are stored in Rails.cache.
module Rack
  class Attack
    # Requests allowed per IP and per minute. Deliberately high: in a gym or during a contest,
    # many climbers share the same public IP.
    REQUESTS_PER_MINUTE = ENV.fetch("RACK_ATTACK_REQUESTS_PER_MINUTE", 1000).to_i

    # Comma separated list of trusted IPs or CIDR (e.g. the server that renders the front end)
    ENV.fetch("RACK_ATTACK_SAFELISTED_IPS", "").split(",").map(&:strip).compact_blank.each do |ip|
      safelist_ip(ip)
    end

    # Paths only requested by vulnerability scanners
    SCANNER_PATHS = %r{\.php\d?(/|\z)|/\.(env|git|aws|ssh)|/wp-(admin|login|content|includes)}i

    class Request < ::Rack::Request
      # Same IP as the one used by `rate_limit` (takes config.action_dispatch.trusted_proxies into account)
      def ip
        @ip ||= (env["action_dispatch.remote_ip"] || super).to_s
      end
    end

    blocklist("scanners") { |request| request.path.match?(SCANNER_PATHS) }

    throttle("requests/ip", limit: REQUESTS_PER_MINUTE, period: 1.minute) do |request|
      # Stripe sends all its webhooks from a few IPs, and they are authenticated by signature
      request.ip unless request.path.start_with?("/services/stripes/")
    end

    self.throttled_responder = lambda do |request|
      match_data = request.env["rack.attack.match_data"]
      retry_after = match_data[:period] - (match_data[:epoch_time] % match_data[:period])

      [
        429,
        { "content-type" => "application/json; charset=utf-8", "retry-after" => retry_after.to_s },
        [ { error: "Too many requests", code_error: "too_many_requests" }.to_json ]
      ]
    end
  end
end

ActiveSupport::Notifications.subscribe(/\A(throttle|blocklist)\.rack_attack\z/) do |_name, _start, _finish, _id, payload|
  request = payload[:request]
  Rails.logger.warn("[Rack::Attack] #{request.env['rack.attack.matched']} #{request.ip} #{request.request_method} #{request.path}")
end
