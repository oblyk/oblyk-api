# frozen_string_literal: true

require "test_helper"
require "rake"

class RefreshDataTownsTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    Rails.application.load_tasks unless Rake::Task.task_defined?("refresh_data:towns")
    Rake::Task["refresh_data:towns"].reenable
  end

  test "it queues the towns without stored version, the most populated first" do
    big_town = Town.create!(name: "Grande", slug_name: "grande", latitude: 45, longitude: 5, population: 90_000, department: departments(:drome))
    out = StringIO.new

    assert_enqueued_jobs(1, only: HistorizeTownJob) { Rake::Task["refresh_data:towns"].invoke("1", out) }

    assert_enqueued_with(job: HistorizeTownJob, args: [ big_town.id ])
    assert_equal "1 towns queued\n", out.string
  end
end
