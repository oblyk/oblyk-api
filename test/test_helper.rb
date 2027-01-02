# frozen_string_literal: true

require "simplecov"
SimpleCov.start "rails" do
  skip "/lib"

  group "Controllers", "app/controllers"
  group "Helpers",     "app/helpers"
  group "Jobs",        "app/jobs"
  group "Mailers",     "app/mailers"
  group "Models",      "app/models"
  group "Serializers", "app/serializers"
  group "Services",    "app/services"
end

ENV["RAILS_ENV"] ||= "test"
ENV["SEND_EMAIL_WITH"] = "smtp"
ENV["MY_COMPET_TOKEN"] = "oblyk-test-token"
ENV["APP_URL"] = "http://localhost:3000"
ENV["PARALLEL_WORKERS"] ||= ENV.fetch("TEST_NUMBER_OF_PROCESSORS", "5")

require_relative "../config/environment"

# After the environment, which loads config/local_env.yml: the local value must not restrict the organizations of the tests
ENV["INTERNAL_ORGANIZATION_IDS"] = ""

require "rails/test_help"
require "minitest/autorun"
require "support/auth_helpers"
require "support/meilisearch_helper"
require "support/rate_limit_helpers"

module ActiveSupport
  class TestCase
    include AuthHelper
    include MeilisearchHelper
    include RateLimitHelper

    # Run tests in parallel with specified workers
    number_of_processors = ENV.fetch("TEST_NUMBER_OF_PROCESSORS", ENV.fetch("PARALLEL_WORKERS", nil))
    parallelize(workers: number_of_processors)

    # Each worker has its own database, but they all share the same Meilisearch server:
    # without its own indexes, a worker could remove a record that another one is searching for.
    parallelize_setup do |worker|
      MeiliSearch::Rails::ClassMethods.prepend(
        Module.new { define_method(:ms_index_uid) { |options = nil| "#{super(options)}_#{worker}" } }
      )
    end

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all
  end
end
