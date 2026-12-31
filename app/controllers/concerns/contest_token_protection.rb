# frozen_string_literal: true

# The token of a contest participant is a short code typed by hand (first name and a few letters), used without account.
# Only wrong tokens are counted: during a contest, all the participants share the public IP of the gym.
module ContestTokenProtection
  WRONG_TOKENS_PER_NAME = 10
  WRONG_TOKENS_PER_CONTEST = 100
  WRONG_TOKENS_PERIOD = 1.hour

  private

  def too_many_wrong_contest_tokens?(token)
    counters = wrong_contest_token_counters(token)
    counters.any? { |key, limit| increment_wrong_contest_tokens(key, 0) >= limit }
  end

  def count_wrong_contest_token(token)
    wrong_contest_token_counters(token).each_key { |key| increment_wrong_contest_tokens(key, 1) }
  end

  def wrong_contest_token_counters(token)
    prefix = "wrong-contest-token/#{@contest.id}/#{request.remote_ip}"
    name = token.to_s.rpartition(".").first.downcase
    { prefix => WRONG_TOKENS_PER_CONTEST, "#{prefix}/#{name}" => WRONG_TOKENS_PER_NAME }
  end

  # An amount of 0 reads the counter. Nil when the cache is unavailable: requests are then accepted.
  def increment_wrong_contest_tokens(key, amount)
    Rails.cache.increment(key, amount, expires_in: WRONG_TOKENS_PERIOD).to_i
  end
end
